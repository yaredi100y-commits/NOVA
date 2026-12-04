import 'package:flutter/material.dart';
import '../../auth/data/winna_auth_service.dart';
import '../data/winna_wallet_service.dart';

const _walletBlue = Color(0xFF20BFFF);
const _walletPanel = Color(0xFFF3F6FA);

class WinnaWalletScreen extends StatefulWidget {
  const WinnaWalletScreen({super.key, required this.authService});
  final WinnaAuthService authService;
  @override
  State<WinnaWalletScreen> createState() => _WinnaWalletScreenState();
}

class _WinnaWalletScreenState extends State<WinnaWalletScreen> {
  late final WinnaWalletService _service;
  Map<String, dynamic>? _wallet;
  List<Map<String, dynamic>> _transactions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = WinnaWalletService(auth: widget.authService);
    _load();
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([_service.fetchWallet(), _service.fetchTransactions()]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _transactions = results[1] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  num _number(dynamic value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (parsed == null) return 'Date unavailable';
    final day = parsed.day.toString().padLeft(2, '0');
    final month = parsed.month.toString().padLeft(2, '0');
    final hour = parsed.hour.toString().padLeft(2, '0');
    final minute = parsed.minute.toString().padLeft(2, '0');
    return '$day/$month/${parsed.year} · $hour:$minute';
  }

  String _label(String value) => value.toLowerCase().split('_')
      .map((part) => part.isEmpty ? part : part[0].toUpperCase() + part.substring(1))
      .join(' ');

  @override
  Widget build(BuildContext context) {
    final balance = _number(_wallet?['balance']);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Wallet & Coins'), actions: [
        IconButton(tooltip: 'Refresh', onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh)),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: const Color(0xFFEAF8FF),
                borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.account_balance_wallet_outlined, color: _walletBlue),
                  SizedBox(width: 8),
                  Text('YOUR COINS', style: TextStyle(color: Color(0xFF31566A),
                    fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                ]),
                const SizedBox(height: 14),
                if (_loading && _wallet == null)
                  const SizedBox(height: 42, child: Align(alignment: Alignment.centerLeft,
                    child: SizedBox(width: 26, height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5))))
                else
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(balance.toStringAsFixed(balance % 1 == 0 ? 0 : 2),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800,
                        color: Color(0xFF102A43))),
                    const SizedBox(width: 8),
                    const Padding(padding: EdgeInsets.only(bottom: 5),
                      child: Text('Coins', style: TextStyle(color: Color(0xFF31566A),
                        fontWeight: FontWeight.w600))),
                  ]),
                const SizedBox(height: 8),
                const Text('Your balance and completed wallet activity appear here.',
                  style: TextStyle(color: Color(0xFF526B7A), fontSize: 13)),
              ]),
            ),
            const SizedBox(height: 24),
            Row(children: [
              const Expanded(child: Text('Transaction history',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              Text('${_transactions.length}', style: const TextStyle(color: Colors.black54)),
            ]),
            const SizedBox(height: 10),
            if (_loading && _transactions.isEmpty)
              const Padding(padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: _walletPanel,
                  borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  const Icon(Icons.cloud_off_outlined, color: _walletBlue, size: 32),
                  const SizedBox(height: 8),
                  const Text('Could not load Wallet data',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(_error!, textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54)),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ]),
              )
            else if (_transactions.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: _walletPanel,
                  borderRadius: BorderRadius.circular(14)),
                child: const Column(children: [
                  Icon(Icons.receipt_long_outlined, color: _walletBlue, size: 34),
                  SizedBox(height: 8),
                  Text('No transactions yet', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text('When Coins activity is available, your transaction records will appear here.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                ]),
              )
            else
              ..._transactions.map(_transactionTile),
            const SizedBox(height: 18),
            const Text('Coin purchases and transfers are not available yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _transactionTile(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'TRANSACTION';
    final amount = _number(item['amount']);
    final incoming = type == 'GIFT_RECEIVED' || type == 'PROMOTION_REWARD';
    final outgoing = type == 'GIFT_SENT';
    final description = item['description']?.toString();
    final amountLabel = incoming ? '+${amount.toStringAsFixed(0)}'
        : outgoing ? '-${amount.toStringAsFixed(0)}' : amount.toStringAsFixed(0);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: _walletPanel, borderRadius: BorderRadius.circular(13)),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: Colors.white,
          child: Icon(incoming ? Icons.south_west
            : outgoing ? Icons.north_east : Icons.swap_horiz,
            color: _walletBlue, size: 20)),
        title: Text(description?.isNotEmpty == true ? description! : _label(type),
          maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${_label(type)} · ${_date(item['createdAt'])}'),
        trailing: Text(amountLabel, style: TextStyle(fontWeight: FontWeight.w700,
          color: incoming ? Colors.green.shade700 : Colors.black87)),
      ),
    );
  }
}
