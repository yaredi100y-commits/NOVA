import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:winna_mobile/features/auth/data/winna_auth_service.dart';
import 'package:winna_mobile/features/profile/data/winna_profile_service.dart';

class _TestAuthService extends WinnaAuthService {
  @override
  Future<String?> accessToken() async => 'test-access-token';
}

void main() {
  group('WINNA follow API client', () {
    test('loads SELF follow status with bearer authentication', () async {
      http.Request? requested;
      final service = WinnaProfileService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(jsonEncode({
            'status': 'SELF',
            'isFollowing': false,
          }), 200);
        }),
        auth: _TestAuthService(),
        baseUrl: 'https://api.winna.test/',
      );
      addTearDown(service.close);

      final result = await service.fetchFollowStatus('creator-1');

      expect(requested!.method, 'GET');
      expect(requested!.url.toString(),
          'https://api.winna.test/api/v1/users/creator-1/follow-status');
      expect(requested!.headers['Authorization'], 'Bearer test-access-token');
      expect(result['status'], 'SELF');
      expect(result['isFollowing'], false);
    });

    test('sends follow request and preserves PENDING response', () async {
      http.Request? requested;
      final service = WinnaProfileService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(jsonEncode({
            'status': 'PENDING',
            'isFollowing': false,
          }), 201);
        }),
        auth: _TestAuthService(),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final result = await service.followUser('private-creator');

      expect(requested!.method, 'POST');
      expect(requested!.url.path, '/api/v1/users/private-creator/follow');
      expect(requested!.headers['Authorization'], 'Bearer test-access-token');
      expect(result['status'], 'PENDING');
      expect(result['isFollowing'], false);
    });

    test('sends follow request and preserves ACCEPTED response', () async {
      final service = WinnaProfileService(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          return http.Response(jsonEncode({
            'status': 'ACCEPTED',
            'isFollowing': true,
          }), 201);
        }),
        auth: _TestAuthService(),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final result = await service.followUser('public-creator');

      expect(result['status'], 'ACCEPTED');
      expect(result['isFollowing'], true);
    });

    test('sends DELETE when unfollowing', () async {
      http.Request? requested;
      final service = WinnaProfileService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(jsonEncode({
            'status': 'NONE',
            'isFollowing': false,
          }), 200);
        }),
        auth: _TestAuthService(),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await service.unfollowUser('creator-1');

      expect(requested!.method, 'DELETE');
      expect(requested!.url.path, '/api/v1/users/creator-1/follow');
    });

    test('does not convert failed follow responses into success', () async {
      final service = WinnaProfileService(
        client: MockClient((_) async => http.Response(
          jsonEncode({'message': 'Follow request blocked'}),
          403,
        )),
        auth: _TestAuthService(),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.followUser('blocked-creator'),
        throwsA(isA<WinnaProfileException>()),
      );
    });
  });
}
