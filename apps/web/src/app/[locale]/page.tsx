import { setRequestLocale } from 'next-intl/server';
import WinnaHome from '@/components/home/winna-home';

export default async function HomePage({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params;
  setRequestLocale(locale);
  return <WinnaHome />;
}
