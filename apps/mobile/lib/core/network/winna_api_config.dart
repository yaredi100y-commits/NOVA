/// Compile-time configuration for the WINNA API.
/// Set with --dart-define=WINNA_API_BASE_URL=https://api.example.com
class WinnaApiConfig {
  WinnaApiConfig._();

  static const String baseUrl = String.fromEnvironment('WINNA_API_BASE_URL');

  static bool get isConfigured => baseUrl.trim().isNotEmpty;

  static Uri publicFeedUri({
    String? type,
    String? cursor,
    String? mode,
    int limit = 20,
    String? overrideBaseUrl,
  }) {
    final selectedBase = (overrideBaseUrl ?? baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw StateError('WINNA_API_BASE_URL has not been configured.');
    }
    final normalizedBase = selectedBase.replaceFirst(RegExp(r'/+$'), '');
    final query = <String, String>{'limit': '$limit'};
    if (type != null && type.isNotEmpty) query['type'] = type;
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    if (mode != null && mode.isNotEmpty) query['mode'] = mode;
    return Uri.parse('$normalizedBase/api/v1/content/public/feed')
        .replace(queryParameters: query);
  }
}
