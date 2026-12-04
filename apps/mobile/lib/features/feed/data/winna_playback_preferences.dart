import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class WinnaPlaybackPreferences {
  WinnaPlaybackPreferences({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _autoplayKey = 'winna_playback_autoplay';
  static const _mutedKey = 'winna_playback_muted';
  final FlutterSecureStorage _storage;

  Future<bool> get autoplay async =>
      (await _storage.read(key: _autoplayKey)) != 'false';

  Future<bool> get startMuted async =>
      (await _storage.read(key: _mutedKey)) == 'true';

  Future<void> setAutoplay(bool value) =>
      _storage.write(key: _autoplayKey, value: value.toString());

  Future<void> setStartMuted(bool value) =>
      _storage.write(key: _mutedKey, value: value.toString());
}
