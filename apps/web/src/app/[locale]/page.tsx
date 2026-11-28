import { getTranslations, setRequestLocale } from 'next-intl/server';

export default async function HomePage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  setRequestLocale(locale);
  const t = await getTranslations('Home');

  return (
    <main>
      <h1>{t('welcome')}</h1>
      <nav aria-label="Main navigation">
        <span>{t('home')}</span>
        {' · '}
        <span>{t('watch')}</span>
        {' · '}
        <span>{t('discover')}</span>
        {' · '}
        <span>{t('listen')}</span>
        {' · '}
        <span>{t('profile')}</span>
      </nav>
    </main>
  );
}