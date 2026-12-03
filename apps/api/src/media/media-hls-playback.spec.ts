import { InternalServerErrorException } from '@nestjs/common';
import { MediaStorageService } from './media-storage.service';

describe('MediaStorageService HLS playback credentials', () => {
  const makeService = (values: Record<string, string | undefined>) => new MediaStorageService(
    {} as never,
    { get: (key: string) => values[key] } as never,
    {} as never,
    {} as never,
  );

  it('fails closed when CloudFront signing is not configured', async () => {
    const service = makeService({});
    await expect(
      service.createHlsPlaybackCredentials(
        'processed/user-1/asset-1/hls/index.m3u8',
        'processed/user-1/asset-1/hls/',
      ),
    ).rejects.toBeInstanceOf(InternalServerErrorException);
  });

  it('rejects an HLS prefix outside the processed media namespace', async () => {
    const service = makeService({
      CDN_BASE_URL: 'https://cdn.example',
      CDN_KEY_PAIR_ID: 'test-key-pair',
      CDN_PRIVATE_KEY: 'not-used',
    });
    await expect(
      service.createHlsPlaybackCredentials('uploads/user-1/hls/index.m3u8', 'uploads/user-1/hls/'),
    ).rejects.toThrow('HLS storage references are invalid');
  });

  it('rejects playlist paths that escape the signed asset prefix', async () => {
    const service = makeService({
      CDN_BASE_URL: 'https://cdn.example',
      CDN_KEY_PAIR_ID: 'test-key-pair',
      CDN_PRIVATE_KEY: 'not-used',
    });
    await expect(
      service.createHlsPlaybackCredentials(
        'processed/user-1/other/hls/index.m3u8',
        'processed/user-1/asset-1/hls/',
      ),
    ).rejects.toThrow('HLS storage references are invalid');
  });

  it('requires an HTTPS CDN base URL', async () => {
    const service = makeService({
      CDN_BASE_URL: 'http://cdn.example',
      CDN_KEY_PAIR_ID: 'test-key-pair',
      CDN_PRIVATE_KEY: 'not-used',
    });
    await expect(
      service.createHlsPlaybackCredentials(
        'processed/user-1/asset-1/hls/index.m3u8',
        'processed/user-1/asset-1/hls/',
      ),
    ).rejects.toThrow('CDN base URL must be HTTPS');
  });
});
