import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_mobile/features/feed/data/public_feed_service.dart';

void main() {
  group('PublicFeedService', () {
    test('parses public feed items and pagination cursor', () async {
      Uri? requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        expect(request.headers['Accept'], 'application/json');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'content-1',
                'type': 'POST',
                'body': 'Public hello',
                'author': {
                  'profile': {'displayName': 'Amina', 'username': 'amina'}
                },
                'media': null,
              }
            ],
            'nextCursor': 'next-content-id',
          }),
          200,
        );
      });
      final service = PublicFeedService(
        client: client,
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final page = await service.fetchPage(limit: 10, type: 'POST');

      expect(requestedUri!.host, 'api.winna.test');
      expect(requestedUri!.path, '/api/v1/content/public/feed');
      expect(requestedUri!.queryParameters['limit'], '10');
      expect(requestedUri!.queryParameters['type'], 'POST');
      expect(page.items, hasLength(1));
      expect(page.items.single.body, 'Public hello');
      expect(page.items.single.authorName, 'Amina');
      expect(page.items.single.username, 'amina');
      expect(page.nextCursor, 'next-content-id');
    });

    test('records authenticated Watch progress', () async {
      http.Request? requested;
      final service = PublicFeedService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(
            jsonEncode({'recorded': true, 'watchedSeconds': 8, 'completed': false}),
            200,
          );
        }),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await service.recordWatchProgress(
        contentId: 'video-123',
        accessToken: 'test-token',
        watchedSeconds: 8,
      );

      expect(requested!.method, 'POST');
      expect(requested!.url.path, '/api/v1/content/video-123/view');
      expect(requested!.headers['Authorization'], 'Bearer test-token');
      expect(jsonDecode(requested!.body), {
        'watchedSeconds': 8,
        'completed': false,
      });
    });

    test('requests guest HLS playback credentials without forcing sign-in', () async {
      http.Request? requested;
      final service = PublicFeedService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(jsonEncode({
            'playbackType': 'HLS',
            'playlistUrl': 'https://cdn.winna.test/processed/video/hls/index.m3u8',
            'cookieHeader': 'CloudFront-Policy=policy; CloudFront-Signature=signature; CloudFront-Key-Pair-Id=key',
            'expiresAt': '2026-12-03T12:05:00.000Z',
            'expiresInSeconds': 300,
          }), 200);
        }),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final playback = await service.createAuthorizedPlayback(contentId: 'video-123');

      expect(requested!.url.path, '/api/v1/content/video-123/playback/guest');
      expect(requested!.headers.containsKey('Authorization'), isFalse);
      expect(playback.url, 'https://cdn.winna.test/processed/video/hls/index.m3u8');
      expect(playback.headers['Cookie'], contains('CloudFront-Policy=policy'));
      expect(playback.expiresInSeconds, 300);
    });

    test('requests authenticated HLS playback credentials for a signed-in viewer', () async {
      http.Request? requested;
      final service = PublicFeedService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(jsonEncode({
            'playbackType': 'HLS',
            'playlistUrl': 'https://cdn.winna.test/processed/video/hls/index.m3u8',
            'cookieHeader': 'CloudFront-Policy=policy; CloudFront-Signature=signature; CloudFront-Key-Pair-Id=key',
            'expiresInSeconds': 300,
          }), 200);
        }),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final playback = await service.createAuthorizedPlayback(
        contentId: 'video-123',
        accessToken: 'session-token',
      );

      expect(requested!.url.path, '/api/v1/content/video-123/playback');
      expect(requested!.headers['Authorization'], 'Bearer session-token');
      expect(playback.headers['Cookie'], isNotEmpty);
    });

    test('maps forbidden playback authorization to the typed permission error', () async {
      final service = PublicFeedService(
        client: MockClient((_) async => http.Response(
          jsonEncode({'message': 'Age restriction applies'}),
          403,
        )),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.createAuthorizedPlayback(contentId: 'video-123'),
        throwsA(
          isA<PublicFeedException>().having(
            (error) => error.message,
            'message',
            'You do not have permission to watch this video.',
          ),
        ),
      );
    });

    test('rejects playback responses without HTTPS playlist or signed cookies', () async {
      final service = PublicFeedService(
        client: MockClient((_) async => http.Response(jsonEncode({
          'playbackType': 'HLS',
          'playlistUrl': 'http://cdn.winna.test/video/index.m3u8',
          'cookieHeader': 'CloudFront-Policy=policy',
          'expiresInSeconds': 300,
        }), 200)),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.createAuthorizedPlayback(contentId: 'video-123'),
        throwsA(isA<PublicFeedException>()),
      );
    });

    test('rejects HLS cookie lifetimes outside the server 60-900 second range', () async {
      for (final seconds in [59, 901]) {
        final service = PublicFeedService(
          client: MockClient((_) async => http.Response(jsonEncode({
            'playbackType': 'HLS',
            'playlistUrl': 'https://cdn.winna.test/processed/video/hls/index.m3u8',
            'cookieHeader': 'CloudFront-Policy=policy; CloudFront-Signature=signature; CloudFront-Key-Pair-Id=key',
            'expiresInSeconds': seconds,
          }), 200)),
          baseUrl: 'https://api.winna.test',
        );
        addTearDown(service.close);

        await expectLater(
          service.createAuthorizedPlayback(contentId: 'video-123'),
          throwsA(isA<PublicFeedException>()),
        );
      }
    });

    test('requests an authenticated URL for an allowed Watch download', () async {
      http.Request? requested;
      final service = PublicFeedService(
        client: MockClient((request) async {
          requested = request;
          return http.Response(
            jsonEncode({'url': 'https://cdn.winna.test/video.mp4'}),
            200,
          );
        }),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      final url = await service.createAuthorizedDownloadUrl(
        contentId: 'video-123',
        accessToken: 'session-token',
      );

      expect(url, 'https://cdn.winna.test/video.mp4');
      expect(requested!.method, 'GET');
      expect(requested!.url.path, '/api/v1/content/video-123/download');
      expect(requested!.headers['Authorization'], 'Bearer session-token');
    });

    test('rejects Watch download when creator has disabled it', () async {
      final service = PublicFeedService(
        client: MockClient((_) async => http.Response(
          jsonEncode({'message': 'The creator has disabled downloads'}),
          403,
        )),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.createAuthorizedDownloadUrl(
          contentId: 'video-123',
          accessToken: 'session-token',
        ),
        throwsA(isA<PublicFeedException>()),
      );
    });

    test('reports non-success server responses', () async {
      final service = PublicFeedService(
        client: MockClient((_) async => http.Response('Unavailable', 503)),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.fetchPage(),
        throwsA(isA<PublicFeedException>()),
      );
    });

    test('rejects limits outside the API range', () async {
      final service = PublicFeedService(
        client: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: 'https://api.winna.test',
      );
      addTearDown(service.close);

      await expectLater(
        service.fetchPage(limit: 100),
        throwsArgumentError,
      );
    });
  });
}
