# WINNA Mobile

Flutter application scaffold for Android and iOS. English is the initial default locale; Swahili, French, Arabic, and Spanish are also configured.

## Google Mobile Ads foundation

The mobile app includes the official `google_mobile_ads` Flutter plugin and a consent-gated bootstrap service:

- `lib/services/google_mobile_ads_service.dart` refreshes UMP consent information on each enabled app launch.
- It displays any required consent form and checks Google's `canRequestAds()` result.
- It initializes Mobile Ads only when the feature flag is enabled and UMP permits ad requests.
- The service exposes whether a privacy-options entry point is required, and a method to open that form.
- `lib/widgets/winna_google_test_banner.dart` provides a reusable, consent-gated test banner using Google's official Android/iOS sample banner unit IDs only.
- The test banner is not yet mounted on a production screen. Ads remain disabled by default, so the default app makes no ad requests or displays ad inventory.

### Feature flag

The default build leaves Google Ads disabled. Only enable it after an authorized business administrator has created the publisher apps, configured privacy messages, and added the platform-specific AdMob App IDs to the native project:

```sh
flutter run --dart-define=WINNA_GOOGLE_ADS_ENABLED=true
```

The Android `com.google.android.gms.ads.APPLICATION_ID` manifest entry and iOS `GADApplicationIdentifier` Info.plist entry are required before SDK initialization. The publishing identifiers selected for both platforms are `com.winnagroup.winna` (Android applicationId and iOS bundle identifier). The native project workflow generates both platform folders and applies the `WINNA` display name. Verify the generated Gradle and Xcode settings in CI before using this identifier in store submissions. Do not enable the flag in a release build until those platform files and the CMP configuration are complete.

No live Ad Unit IDs are hardcoded. Use Google's official test ad units and registered test devices when the banner/ad placement layer is added. Never click live ads during development.

## CI

The `WINNA Mobile CI` workflow runs Flutter dependency installation, static analysis, and tests for changes under `apps/mobile/`.

## Official references

- Google Mobile Ads Flutter setup: https://developers.google.com/admob/flutter/quick-start
- Google UMP consent for Flutter: https://developers.google.com/admob/flutter/privacy
- Flutter package: https://pub.dev/packages/google_mobile_ads
