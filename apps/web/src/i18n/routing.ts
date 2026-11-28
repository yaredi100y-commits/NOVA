import { defineRouting } from 'next-intl/routing';

export const routing = defineRouting({
  locales: ['en', 'sw', 'fr', 'ar', 'es'],
  defaultLocale: 'en',
  localePrefix: 'always',
});