# WINNA Shared Localization Contract

This directory is the canonical locale registry for all WINNA clients and services.

- Default locale: `en`
- Supported locales: `en`, `sw`, `fr`, `ar`, `es`
- Fallback locale: `en`
- Arabic uses right-to-left direction.

Clients must not silently override a user's explicit language choice. User-generated content language remains independent from interface locale.

When adding or changing locale metadata, update this registry and keep Flutter and Web locale resources in sync. Translation keys should be stable and checked for missing values in CI.