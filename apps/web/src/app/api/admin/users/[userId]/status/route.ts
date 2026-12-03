import { NextRequest, NextResponse } from 'next/server';

type RouteContext = { params: Promise<{ userId: string }> };

export async function POST(request: NextRequest, context: RouteContext) {
  const authorization = request.headers.get('authorization');
  const apiBase = process.env.WINNA_API_URL;
  const { userId } = await context.params;

  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    return NextResponse.json({ message: 'Invalid user ID' }, { status: 400 });
  }
  if (!authorization?.startsWith('Bearer ')) {
    return NextResponse.json({ message: 'Bearer token is required' }, { status: 401 });
  }
  if (!apiBase) {
    return NextResponse.json({ message: 'WINNA_API_URL is not configured on the web server' }, { status: 503 });
  }

  const payload = await request.json().catch(() => null);
  if (!payload || !['ACTIVE', 'SUSPENDED'].includes(payload.status)) {
    return NextResponse.json({ message: 'Invalid account status' }, { status: 400 });
  }

  try {
    const upstream = await fetch(`${apiBase.replace(/\/$/, '')}/admin/users/${userId}/status`, {
      method: 'POST',
      headers: { Authorization: authorization, Accept: 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: payload.status }),
      cache: 'no-store',
    });
    const body = await upstream.json().catch(() => ({ message: 'Invalid API response' }));
    return NextResponse.json(body, { status: upstream.status });
  } catch {
    return NextResponse.json({ message: 'Unable to reach WINNA API' }, { status: 502 });
  }
}
