/// AdMob is temporarily excluded from the startup-isolation build.
/// Reintroduce the SDK only after the base app has been verified on-device.
class GoogleMobileAdsService {
  GoogleMobileAdsService._();

  static final GoogleMobileAdsService instance = GoogleMobileAdsService._();

  bool get isEnabled => false;
  bool get isInitialized => false;
  bool get privacyOptionsRequired => false;

  Future<bool> prepare() async => false;

  Future<bool> showPrivacyOptions() async => false;
}
