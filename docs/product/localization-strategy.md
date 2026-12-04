# WINNA Localization Strategy

**Decision status:** Approved initial product direction  
**Default application language:** English (en)  
**Initial supported languages:** 5

## 1. Initial language set

| Language | Locale | Role |
|---|---|---|
| English | en | Default application language |
| Kiswahili | sw | Initial supported language |
| French | fr | Initial supported language |
| Arabic | ar | Initial supported language; RTL required |
| Spanish | es | Initial supported language |

English is the canonical default locale for first launch, fallback strings, and untranslated interface content. The app must still provide a visible language selector so users can choose another supported language.

## 2. Language selection behavior

1. On first launch, use English as the default.
2. Show the selected language in Settings and provide a clear language selector.
3. Persist the user's explicit language choice to their account when signed in and locally on the device when signed out.
4. An explicit user choice takes precedence over the device locale.
5. If device-language suggestions are introduced, ask the user before changing from English; do not silently override the default or an explicit choice.
6. If a translation key is missing, fall back to English.
7. Changing the app language must not change the language of user-generated content.

## 3. Engineering requirements

- Use locale identifiers consistently: en, sw, fr, ar, es.
- Keep interface strings out of UI source code; use translation resource files.
- Use stable translation keys, pluralization support, and locale-aware date, time, number, and currency formatting.
- Support Arabic right-to-left (RTL) layout, text direction, mirroring of directional icons where appropriate, and mixed Arabic/Latin text.
- Do not assume every language uses the same text length; test responsive layouts and text expansion.
- Localize accessibility labels, validation messages, notifications, onboarding, settings, and transactional messages.
- Keep content language metadata separate from the application interface language.
- Store timestamps in UTC and format them for the user's locale and time zone.
- Use Unicode-safe storage and search; test sorting and search behavior for supported scripts.
- Provide translation review by fluent speakers before production release. Machine translation alone is not sufficient for legal, safety, payment, or policy text.

## 4. Platform consistency

The same locale set and translation keys should be maintained across Flutter mobile apps and the Next.js web app. Shared locale identifiers and documented translation contracts should prevent inconsistent labels and fallback behavior.

## 5. Quality checks

- English is selected by default on a clean first install.
- User language choice persists across app restarts and sign-in where account sync is available.
- Missing translation keys fall back to English without crashing.
- Arabic screens render correctly in RTL, including forms, navigation, media controls, and mixed-direction text.
- Dates, numbers, and currencies are formatted using locale-aware APIs.
- Long translated strings do not overflow or hide controls.
- Automated checks detect missing and unused translation keys.
- Critical legal, privacy, safety, and payment strings receive human linguistic review.

## 6. Future expansion

Additional languages may be added based on audience demand, regional launch plans, translation quality, support readiness, and legal requirements. Adding a language must not change English as the default unless a future product decision explicitly changes this policy.
