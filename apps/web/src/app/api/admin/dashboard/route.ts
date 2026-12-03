import { NextRequest, NextResponse } from 'next/server';

const allowedResources = new Set(['overview', 'users', 'content', 'moderation']);

export async function GET(request: NextRequest) {
  const resource = request.nextUrl.searchParams.get('resource') ?? '';
  const authorization = request.headers.get('authorization');
  const apiBase = process.env.WINNA_API_URL;

  if (!allowedResources.has(resource)) {
    return NextResponse.json({ message: 'Invalid dashboard resource' }, { status: 400 });
  }
  if (!authorization?.startsWith('Bearer ')) {
    return NextResponse.json({ message: 'Bearer token is required' }, { status: 401 });
  }
  if (!apiBase) {
    return NextResponse.json({ message: 'WINNA_API_URL is not configured on the web server' }, { status: 503 });
  }

  try {
    const upstream = await fetch(`${apiBase.replace(/\/$/, '')}/admin/dashboard/${resource}`, {
      headers: { Authorization: authorization, Accept: 'application/json' },
      cache: 'no-store',
    });
    const body = await upstream.json().catch(() => ({ message: 'Invalid API response' }));
    return NextResponse.json(body, { status: upstream.status });
  } catch {
    return NextResponse.json({ message: 'Unable to reach WINNA API' }, { status: 502 });
  }
}
