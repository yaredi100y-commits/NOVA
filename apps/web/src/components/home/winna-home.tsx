'use client';

import { FormEvent, useCallback, useEffect, useState } from 'react';

type FeedItem = {
  id: string;
  type?: string;
  title?: string | null;
  body?: string | null;
  author?: { profile?: { displayName?: string | null; username?: string | null; avatarUrl?: string | null } };
  media?: { url?: string; mediaUrl?: string; thumbnailUrl?: string; mimeType?: string } | null;
};

type FeedPage = { items: FeedItem[]; nextCursor?: string | null };

const apiBase = (process.env.NEXT_PUBLIC_WINNA_API_URL ?? '').replace(/\/+$/, '');

async function apiRequest<T>(path: string, body?: unknown): Promise<T> {
  if (!apiBase) throw new Error('WINNA API haijaunganishwa. Weka NEXT_PUBLIC_WINNA_API_URL kwenye mazingira ya Web.');
  const response = await fetch(`${apiBase}/api/v1/${path}`, {
    method: body === undefined ? 'GET' : 'POST',
    headers: { Accept: 'application/json', ...(body === undefined ? {} : { 'Content-Type': 'application/json' }) },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    cache: 'no-store',
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    const message = payload?.message;
    throw new Error(Array.isArray(message) ? message.join(', ') : typeof message === 'string' ? message : `Ombi limeshindwa (HTTP ${response.status}).`);
  }
  return payload as T;
}

export default function WinnaHome() {
  const [items, setItems] = useState<FeedItem[]>([]);
  const [cursor, setCursor] = useState<string | null>(null);
  const [loadingFeed, setLoadingFeed] = useState(false);
  const [feedError, setFeedError] = useState('');
  const [mode, setMode] = useState<'browse' | 'login' | 'register' | 'verify' | 'forgot' | 'reset'>('browse');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [username, setUsername] = useState('');
  const [dateOfBirth, setDateOfBirth] = useState('');
  const [termsAccepted, setTermsAccepted] = useState(false);
  const [privacyAccepted, setPrivacyAccepted] = useState(false);
  const [code, setCode] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [accessToken, setAccessToken] = useState('');
  const [refreshToken, setRefreshToken] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');

  const loadFeed = useCallback(async (next?: string | null) => {
    setLoadingFeed(true);
    setFeedError('');
    try {
      const query = new URLSearchParams({ limit: '20', mode: 'FOR_YOU' });
      if (next) query.set('cursor', next);
      const page = await apiRequest<FeedPage>(`content/public/feed?${query.toString()}`);
      setItems((current) => next ? [...current, ...(page.items ?? [])] : (page.items ?? []));
      setCursor(page.nextCursor ?? null);
    } catch (error) {
      setFeedError(error instanceof Error ? error.message : 'Maudhui hayakuweza kupakiwa.');
    } finally {
      setLoadingFeed(false);
    }
  }, []);


  useEffect(() => { void loadFeed(); }, [loadFeed]);

  // Keep credentials in memory only and rotate the refresh token before expiry.
  useEffect(() => {
    if (!accessToken || !refreshToken) return;
    let expiresAt = 0;
    try {
      const encoded = accessToken.split('.')[1];
      if (encoded) {
        const normalized = encoded.replace(/-/g, '+').replace(/_/g, '/');
        const padded = normalized.padEnd(Math.ceil(normalized.length / 4) * 4, '=');
        expiresAt = Number(JSON.parse(atob(padded)).exp) * 1000;
      }
    } catch {
      expiresAt = 0;
    }
    if (!expiresAt) return;
    const timer = window.setTimeout(async () => {
      try {
        const rotated = await apiRequest<{ accessToken: string; refreshToken: string }>(
          'auth/refresh',
          { refreshToken },
        );
        if (!rotated.accessToken || !rotated.refreshToken) {
          throw new Error('Jibu la kuhuisha kikao halijakamilika.');
        }
        setAccessToken(rotated.accessToken);
        setRefreshToken(rotated.refreshToken);
      } catch {
        setAccessToken('');
        setRefreshToken('');
        setMessage('Kikao kimeisha. Tafadhali ingia tena.');
      }
    }, Math.max(0, expiresAt - Date.now() - 60_000));
    return () => window.clearTimeout(timer);
  }, [accessToken, refreshToken]);


  async function submitAuth(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setMessage('');
    try {
      if (mode === 'forgot') {
        await apiRequest('auth/password/forgot', { email });
        setMode('reset');
        setMessage('Ikiwa akaunti inalingana na barua pepe hii, utapokea namba ya kurejesha nenosiri.');
      } else if (mode === 'reset') {
        await apiRequest('auth/password/reset', { email, code, newPassword });
        setMode('login');
        setPassword('');
        setNewPassword('');
        setCode('');
        setMessage('Nenosiri limebadilishwa. Sasa unaweza kuingia.');
      } else if (mode === 'register') {
        await apiRequest('auth/register', {
          email, password, displayName, username, dateOfBirth,
          termsAccepted, privacyAccepted,
        });
        setMode('verify');
        setMessage('Akaunti imeundwa. Angalia barua pepe yako kwa namba ya uthibitishaji ya tarakimu sita.');
      } else if (mode === 'verify') {
        const result = await apiRequest<{ accessToken: string; refreshToken: string }>('auth/verify-email', { email, code });
        setAccessToken(result.accessToken);
        setRefreshToken(result.refreshToken);
        setMode('browse');
        setMessage('Barua pepe imethibitishwa. Umeingia WINNA.');
      } else {
        const result = await apiRequest<{ accessToken: string; refreshToken: string }>('auth/login', { email, password });
        setAccessToken(result.accessToken);
        setRefreshToken(result.refreshToken);
        setMode('browse');
        setMessage('Umeingia WINNA kikamilifu.');
      }
    } catch (error) {
      setMessage(error instanceof Error ? error.message : 'Ombi halikufanikiwa.');
    } finally {
      setBusy(false);
    }
  }

  async function logout() {
    setBusy(true);
    try {
      if (refreshToken) await apiRequest('auth/logout', { refreshToken });
    } catch {
      // Clear the browser session locally even if the network is unavailable.
    } finally {
      setAccessToken('');
      setRefreshToken('');
      setPassword('');
      setBusy(false);
      setMessage('Umetoka kwenye akaunti.');
    }
  }

  return (
    <main className="winna-home">
      <style>{`
        *{box-sizing:border-box}.winna-home{min-height:100vh;background:#f7f9fc;color:#101828;font-family:Arial,sans-serif}
        .top{height:68px;background:#fff;border-bottom:1px solid #e7ebf1;display:flex;align-items:center;justify-content:space-between;padding:0 max(20px,calc((100vw - 1120px)/2));position:sticky;top:0;z-index:5}
        .brand{font-size:25px;font-weight:800;color:#1677d2;letter-spacing:-1px}.actions{display:flex;gap:9px}.btn{border:0;border-radius:10px;padding:11px 16px;font-weight:700;cursor:pointer;background:#1677d2;color:#fff}.btn.secondary{background:#edf4fc;color:#155a9d}.btn:disabled{opacity:.55;cursor:wait}
        .layout{max-width:1120px;margin:0 auto;padding:26px 18px;display:grid;grid-template-columns:minmax(0,1fr) 310px;gap:22px}.feed-title{font-size:22px;margin:0 0 16px}.feed-card,.auth-card,.side-card{background:#fff;border:1px solid #e6ebf2;border-radius:16px;overflow:hidden}.feed-card{margin-bottom:15px}.feed-content{padding:17px}.author{font-weight:700;font-size:14px}.handle{color:#667085;font-size:12px;margin-top:3px}.post-text{white-space:pre-wrap;line-height:1.55;margin:14px 0 4px}.media{width:100%;max-height:600px;object-fit:contain;background:#101828;display:block}.placeholder{min-height:120px;background:#f1f5f9;display:grid;place-items:center;color:#667085}
        .side-card{padding:18px;margin-bottom:14px}.side-card h2{font-size:16px;margin:0 0 9px}.side-card p{font-size:13px;line-height:1.5;color:#667085;margin:0}.auth-card{padding:20px}.auth-card h2{font-size:20px;margin:0 0 8px}.auth-card p{font-size:13px;color:#667085;line-height:1.5}.field{display:block;margin:12px 0}.field span{display:block;font-size:12px;font-weight:700;margin-bottom:6px;color:#344054}.field input{width:100%;padding:12px;border:1px solid #d0d5dd;border-radius:9px;font:inherit}.notice{padding:11px;border-radius:9px;background:#eef6ff;color:#155a9d;font-size:13px;line-height:1.5;margin:12px 0}.error{background:#fff1f0;color:#b42318}.muted{color:#667085;font-size:12px}.switch{background:none;border:0;color:#1677d2;font-weight:700;cursor:pointer;padding:8px 0}
        @media(max-width:780px){.layout{grid-template-columns:1fr}.sidebar{order:-1}.top{padding:0 16px}}
      `}</style>
      <header className="top">
        <div className="brand">WINNA</div>
        <div className="actions">
          {accessToken ? <button className="btn secondary" onClick={logout} disabled={busy}>Log out</button> : <>
            <button className="btn secondary" onClick={() => {setMode('login');setMessage('');}}>Log in</button>
            <button className="btn" onClick={() => {setMode('register');setMessage('');}}>Sign up</button>
          </>}
        </div>
      </header>
      <div className="layout">
        <section>
          <h1 className="feed-title">Home</h1>
          {feedError && <div className="notice error">{feedError}</div>}
          {items.map((item) => {
            const mediaUrl = item.media?.url ?? item.media?.mediaUrl;
            const isVideo = item.media?.mimeType?.startsWith('video/') || item.type === 'VIDEO';
            return <article className="feed-card" key={item.id}>
              {mediaUrl ? (isVideo ? <video className="media" src={mediaUrl} poster={item.media?.thumbnailUrl} controls playsInline preload="metadata" /> : <img className="media" src={mediaUrl} alt={item.title ?? 'WINNA post'} />) : null}
              <div className="feed-content">
                <div className="author">{item.author?.profile?.displayName ?? 'WINNA creator'}</div>
                <div className="handle">{item.author?.profile?.username ? `@${item.author.profile.username}` : ''}</div>
                {item.title && <h2>{item.title}</h2>}
                {item.body && <p className="post-text">{item.body}</p>}
              </div>
            </article>;
          })}
          {!items.length && !loadingFeed && !feedError && <div className="feed-card"><div className="feed-content">Bado hakuna maudhui ya umma ya kuonyesha.</div></div>}
          <button className="btn secondary" onClick={() => void loadFeed(cursor)} disabled={loadingFeed}>
            {loadingFeed ? 'Inapakia…' : cursor ? 'Load more' : items.length ? 'No more posts' : 'Refresh feed'}
          </button>
        </section>
        <aside className="sidebar">
          {(mode === 'login' || mode === 'register' || mode === 'verify' || mode === 'forgot' || mode === 'reset') && !accessToken ? <section className="auth-card">
            <h2>{mode === 'login' ? 'Log in to WINNA' : mode === 'register' ? 'Create your account' : mode === 'verify' ? 'Verify your email' : mode === 'forgot' ? 'Recover password' : 'Set a new password'}</h2>
            <p>{mode === 'verify' || mode === 'reset' ? 'Weka namba ya tarakimu sita iliyotumwa kwenye barua pepe yako.' : 'Unaweza kuvinjari maudhui ya umma kabla ya kujisajili.'}</p>
            <form onSubmit={submitAuth}>
              {mode !== 'verify' && mode !== 'reset' && <label className="field"><span>Email</span><input type="email" required maxLength={320} autoComplete="email" value={email} onChange={(e)=>setEmail(e.target.value)} /></label>}
              {mode === 'register' && <>
                <label className="field"><span>Display name</span><input required minLength={2} maxLength={80} value={displayName} onChange={(e)=>setDisplayName(e.target.value)} /></label>
                <label className="field"><span>Username</span><input required minLength={3} maxLength={30} pattern="[A-Za-z0-9_]+" value={username} onChange={(e)=>setUsername(e.target.value)} /></label>
                <label className="field"><span>Date of birth</span><input type="date" required value={dateOfBirth} onChange={(e)=>setDateOfBirth(e.target.value)} /></label>
              </>}
              {(mode === 'verify' || mode === 'reset') && <label className="field"><span>Verification code</span><input inputMode="numeric" pattern="[0-9]{6}" minLength={6} maxLength={6} required value={code} onChange={(e)=>setCode(e.target.value.replace(/\D/g,'').slice(0,6))} /></label>}
              {(mode === 'login' || mode === 'register') && <label className="field"><span>Password</span><input type="password" required minLength={mode === 'register' ? 12 : 6} maxLength={128} autoComplete={mode === 'register' ? 'new-password' : 'current-password'} value={password} onChange={(e)=>setPassword(e.target.value)} /></label>}
              {mode === 'reset' && <label className="field"><span>New password</span><input type="password" required minLength={12} maxLength={72} autoComplete="new-password" value={newPassword} onChange={(e)=>setNewPassword(e.target.value)} /></label>}
              {mode === 'register' && <>
                <label className="muted" style={{display:'block',margin:'12px 0'}}><input type="checkbox" required checked={termsAccepted} onChange={(e)=>setTermsAccepted(e.target.checked)} /> Nakubali Terms of Service za WINNA.</label>
                <label className="muted" style={{display:'block',margin:'12px 0'}}><input type="checkbox" required checked={privacyAccepted} onChange={(e)=>setPrivacyAccepted(e.target.checked)} /> Nakubali Privacy Policy ya WINNA.</label>
              </>}
              {message && <div className="notice error" role="status">{message}</div>}
              <button className="btn" type="submit" disabled={busy}>{busy ? 'Please wait…' : mode === 'verify' ? 'Verify email' : mode === 'reset' ? 'Change password' : mode === 'forgot' ? 'Send recovery code' : mode === 'register' ? 'Create account' : 'Log in'}</button>
            </form>
            {mode === 'login' && <button className="switch" type="button" onClick={()=>{setMode('forgot');setMessage('');}}>Forgot password?</button>}
            {(mode === 'login' || mode === 'register') && <button className="switch" type="button" onClick={()=>{setMode(mode==='login'?'register':'login');setMessage('');}}>{mode==='login' ? 'Create an account' : 'Already have an account? Log in'}</button>}
            {mode === 'verify' && <button className="switch" type="button" onClick={async()=>{setBusy(true);try{const r=await apiRequest<{message:string}>('auth/resend-verification',{email});setMessage(r.message);}catch(e){setMessage(e instanceof Error?e.message:'Imeshindikana kutuma tena.');}finally{setBusy(false);}}}>Resend verification code</button>}
            {mode === 'reset' && <button className="switch" type="button" onClick={()=>{setMode('forgot');setCode('');setNewPassword('');setMessage('');}}>Request a new recovery code</button>}
          </section> : <section className="side-card">
            <h2>{accessToken ? 'You are signed in' : 'Join WINNA'}</h2>
            <p>{accessToken ? 'Akaunti yako imeunganishwa na huduma za WINNA.' : 'Tazama maudhui ya umma bila akaunti. Kujisajili kunahitajika kwa huduma zinazolindwa.'}</p>
            {!accessToken && <button className="btn" style={{marginTop:14}} onClick={()=>setMode('register')}>Create account</button>}
            {message && <div className="notice" role="status">{message}</div>}
          </section>}
          <section className="side-card"><h2>WINNA</h2><p>One community across Web, Android and iOS. Sign-in and feed data are served by the shared WINNA API.</p></section>
        </aside>
      </div>
    </main>
  );
}
