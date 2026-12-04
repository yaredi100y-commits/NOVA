# Google Ads and publisher monetization integration

## Integration boundaries

WINNA has its own Advertising Engine for campaigns sold to WINNA advertisers. Google monetization is a separate demand/provider integration; it must not bypass WINNA campaign review, accounting, or security controls.

| Surface | Google product / SDK | Intended role |
| --- | --- | --- |
| Android and iOS apps | Google Mobile Ads Flutter plugin (AdMob or Ad Manager inventory) | Request and render approved mobile ad units |
| Web | Google Publisher Tag (GPT) with Google Ad Manager | Request and render web inventory |
| Campaigns bought by WINNA | Google Ads API (separate future integration) | Manage Google Ads campaigns; it is not an ad-serving SDK |

Google's Flutter Mobile Ads plugin supports Android and iOS, not Flutter Web. Web inventory must use GPT. Ad Manager is intended for publishers that need direct-sold inventory and multiple demand sources; AdMob is the simpler mobile app monetization starting point.

## Current repository state

- API provider configuration placeholders are documented in `apps/api/.env.example`.
- All Google integrations are disabled by default.
- No Google account, publisher network, app, ad unit, OAuth client, developer token, or billing profile is assumed to exist.
- No live ad requests are made by this configuration.
- No Google credential or private key belongs in source control or client-side code.

## Required setup by an authorized business administrator

1. Confirm the legal publisher/business owner and the adult account administrator responsible for Google publisher accounts, payments, tax details, and policy acceptance.
2. Create/verify the publisher account(s), add the WINNA website and Android/iOS apps, and complete Google's app/site review requirements.
3. Set the Ad Manager network currency and time zone carefully before creating the first order; Google notes these settings can become locked after the first order.
4. Create inventory units and copy the exact publisher network code, web ad unit path, Android/iOS app IDs, and platform-specific ad unit IDs.
5. Configure the applicable privacy and consent flow (including UMP where required). Do not request personalized ads before the required consent state is available. Provide a non-personalized/limited-ad path where appropriate.
6. Test with Google's official test ad units or registered test devices only. Never click live ads during development.
7. Publish and verify the required app-ads.txt file on the publisher's developer domain where applicable; complete app store and publisher review before production serving.
8. Keep Google Ads API OAuth client secrets, refresh tokens, and developer tokens server-side in a managed secret store. They must never be committed or embedded in a mobile/web bundle.

## Environment variables

The API example file lists only non-secret identifiers and feature flags:

- `GOOGLE_ADS_ENABLED`: master kill switch; keep `false` until the integration has passed policy, consent, and delivery tests.
- `GOOGLE_AD_MANAGER_NETWORK_CODE`: publisher network code (identifier, not a credential).
- `GOOGLE_AD_MANAGER_WEB_AD_UNIT_PATH`: generated web ad unit path.
- `ADMOB_ANDROID_APP_ID`, `ADMOB_IOS_APP_ID`: platform-specific app IDs.
- `ADMOB_ANDROID_BANNER_UNIT_ID`, `ADMOB_IOS_BANNER_UNIT_ID`: platform-specific banner unit IDs.
- `GOOGLE_UMP_ENABLED`: enable only after the consent flow is implemented and tested.

These placeholders are not read by the runtime yet. Adding them does not activate ads. The next implementation step is to add typed configuration validation, the consent-aware mobile SDK adapter, and a client-only GPT component that loads only after the relevant consent/policy gate.

## WINNA ad placement and safety rules

- Reserve clearly labeled ad placements; never disguise ads as user posts or messages.
- Do not place ads in authentication, payment, safety, or sensitive account workflows.
- Avoid intrusive full-screen formats and unexpected navigation.
- Do not infer or target sensitive traits. Use contextual placement and coarse, permitted settings only.
- Enforce frequency caps and an emergency kill switch before enabling production traffic.
- Keep provider reporting separate from WINNA's advertiser billing ledger; reconcile only using documented provider reports.
- Record provider, placement, request/response status, and aggregate metrics without storing unnecessary personal data.

## Official documentation

- [Google Mobile Ads Flutter quick start](https://developers.google.com/admob/flutter/quick-start)
- [Google Mobile Ads test ads](https://developers.google.com/admob/flutter/test-ads)
- [Google UMP consent for Flutter](https://developers.google.com/ad-manager/mobile-ads-sdk/flutter/privacy)
- [Google Ad Manager setup](https://support.google.com/admanager/answer/6013048)
- [Google Publisher Tag setup](https://support.google.com/admanager/answer/2632748)
- [Google Ad Manager and GPT overview](https://support.google.com/admanager/answer/181073)
