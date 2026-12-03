import { NextRequest, NextResponse } from 'next/server';

export async function GET(request: NextRequest) {
  const authorization = request.headers.get('authorization');
  const apiBase = process.env.WINNA_API_URL;
  if (!authorization?.startsWith('Bearer ')) {
    return NextResponse.json({ message: 'Bearer token is required' }, { status: 401 });
  }
  if (!apiBase) {
    return NextResponse.json({ message: 'WINNA_API_URL is not configured on the web server' }, { status: 503 });
  }

  const incoming = request.nextUrl.searchParams;
  const params = new URLSearchParams();
  for (const key of ['search', 'status', 'page', 'pageSize']) {
    const value = incoming.get(key);
    if (value) params.set(key, value);
  }

  try {
    const upstream = await fetch(`${apiBase.replace(/\/$/, '')}/admin/users?${params.toString()}`, {
      headers: { Authorization: authorization, Accept: 'application/json' },
      cache: 'no-store',
    });
    const body = await upstream.json().catch(() => ({ message: 'Invalid API response' }));
    return NextResponse.json(body, { status: upstream.status });
  } catch {
    return NextResponse.json({ message: 'Unable to reach WINNA API' }, { status: 502 });
  }
}
