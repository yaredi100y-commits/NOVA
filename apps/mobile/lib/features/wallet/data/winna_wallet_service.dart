import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaWalletException implements Exception {
  const WinnaWalletException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaWalletService {
  WinnaWalletService({required WinnaAuthService auth, http.Client? client, String? baseUrl})
      : _auth = auth, _client = client ?? http.Client(), _baseUrl = baseUrl;

  final WinnaAuthService _auth;
  final http.Client _client;
  final String? _baseUrl;

  Uri _uri(String path) {
    final base = (_baseUrl ?? WinnaApiConfig.baseUrl).trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const WinnaWalletException('WINNA server is not connected yet.');
    return Uri.parse('$base/api/v1/wallet$path');
  }

  Future<dynamic> _get(String path) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaWalletException('Please sign in to view your Wallet & Coins.');
    }
    try {
      final response = await _client.get(_uri(path), headers: {
        'Accept': 'application/json', 'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 20));
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaWalletException(message is List ? message.join(', ')
          : message?.toString() ?? 'Wallet request failed (HTTP ${response.statusCode}).');
      }
      return decoded;
    } on WinnaWalletException {
      rethrow;
    } on FormatException {
      throw const WinnaWalletException('WINNA returned an invalid Wallet response.');
    } on Exception catch (error) {
      throw WinnaWalletException('Could not connect to WINNA: $error');
    }
  }

  Future<Map<String, dynamic>> fetchWallet() async {
    final value = await _get('');
    if (value is! Map) throw const WinnaWalletException('Invalid Wallet balance response.');
    return Map<String, dynamic>.from(value);
  }

  Future<List<Map<String, dynamic>>> fetchTransactions({int limit = 50}) async {
    final value = await _get('/transactions?limit=${limit.clamp(1, 100)}');
    if (value is! List) throw const WinnaWalletException('Invalid transaction history response.');
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  void close() => _client.close();
}
