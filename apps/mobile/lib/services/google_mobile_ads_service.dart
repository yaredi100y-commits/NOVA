import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Consent-gated Google Mobile Ads bootstrap for Android and iOS.
///
/// Ads remain disabled unless the build explicitly opts in with:
/// --dart-define=NOVA_GOOGLE_ADS_ENABLED=true
///
/// The platform AdMob App IDs must also be configured in the native Android
/// manifest and iOS Info.plist before enabling this flag in a real release.
class GoogleMobileAdsService {
  GoogleMobileAdsService._();

  static final GoogleMobileAdsService instance = GoogleMobileAdsService._();

  static const bool _featureEnabled = bool.fromEnvironment(
    'NOVA_GOOGLE_ADS_ENABLED',
    defaultValue: false,
  );

  Future<bool>? _prepareFuture;
  bool _initialized = false;
  bool _privacyOptionsRequired = false;

  bool get isEnabled => _featureEnabled;
  bool get isInitialized => _initialized;
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  /// Refreshes UMP consent on every app launch and initializes Mobile Ads
  /// only when Google's current consent state permits ad requests.
  Future<bool> prepare() {
    if (!_featureEnabled) return Future<bool>.value(false);
    if (_initialized) return Future<bool>.value(true);
    return _prepareFuture ??= _prepareInternal();
  }

  Future<bool> _prepareInternal() async {
    try {
      final updateCompleted = Completer<void>();

      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
            if (error != null) {
              debugPrint(
                'NOVA Google consent form: ${error.errorCode} '
                '${error.message}',
              );
            }
            if (!updateCompleted.isCompleted) {
              updateCompleted.complete();
            }
          });
        },
        (FormError error) {
          debugPrint(
            'NOVA Google consent update: ${error.errorCode} '
            '${error.message}',
          );
          if (!updateCompleted.isCompleted) {
            updateCompleted.complete();
          }
        },
      );

      await updateCompleted.future;

      // Google requires checking the SDK's current consent state rather than
      // relying on an app-managed cached consent value.
      final canRequestAds =
          await ConsentInformation.instance.canRequestAds();
      _privacyOptionsRequired =
          await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
              PrivacyOptionsRequirementStatus.required;

      if (!canRequestAds) return false;

      await MobileAds.instance.initialize();
      _initialized = true;
      return true;
    } catch (error, stackTrace) {
      debugPrint('NOVA Google Mobile Ads initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  /// Call from a visible privacy-settings control when UMP requires it.
  Future<bool> showPrivacyOptions() async {
    if (!_featureEnabled || !_privacyOptionsRequired) return false;

    final completed = Completer<bool>();
    ConsentForm.showPrivacyOptionsForm((FormError? error) {
      if (error != null) {
        debugPrint(
          'NOVA Google privacy options: ${error.errorCode} '
          '${error.message}',
        );
        if (!completed.isCompleted) completed.complete(false);
        return;
      }
      if (!completed.isCompleted) completed.complete(true);
    });
    return completed.future;
  }
}
