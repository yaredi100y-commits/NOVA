'use client';

import { useCallback, useState } from 'react';

type DashboardData = {
  generatedAt?: string;
  window?: string;
  users?: { total?: number; active?: number; newLast30Days?: number };
  content?: { total?: number; published?: number };
  moderation?: { openReports?: number; inReviewReports?: number };
  media?: { awaitingProcessing?: number };
  security?: { auditEventsLast30Days?: number };
  advertising?: { status?: string; delivery?: string; billing?: string; campaigns?: { total?: number; pendingReview?: number; active?: number } };
};

type Stats = Record<string, unknown>;
type AdminUser = {
  id: string; email: string; status: string; createdAt: string;
  profile?: { displayName?: string | null; username?: string | null; accountType?: string | null };
  roles: string[];
};
type UserList = { items: AdminUser[]; pagination: { page: number; pageSize: number; total: number; totalPages: number } };

const resources = ['overview', 'users', 'content', 'moderation'] as const;
type Resource = (typeof resources)[number];

const labels: Record<Resource, string> = {
  overview: 'Muhtasari',
  users: 'Watumiaji',
  content: 'Maudhui',
  moderation: 'Usimamizi',
};

function number(value: unknown) {
  return typeof value === 'number' ? value.toLocaleString() : '—';
}

export default function AdminDashboardPage() {
  const [token, setToken] = useState('');
  const [data, setData] = useState<Partial<Record<Resource, Stats>>>({});
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [active, setActive] = useState<Resource>('overview');
  const [users, setUsers] = useState<UserList | null>(null);
  const [userSearch, setUserSearch] = useState('');
  const [userStatus, setUserStatus] = useState('ALL');
  const [userPage, setUserPage] = useState(1);
  const [userBusy, setUserBusy] = useState(false);
  const [userMessage, setUserMessage] = useState('');

  const loadDashboard = useCallback(async () => {
    if (!token.trim()) {
      setError('Weka JWT access token ya akaunti yenye ruhusa ya PLATFORM_OWNER.');
      return;
    }
    setLoading(true);
    setError('');
    try {
      const results = await Promise.all(resources.map(async (resource) => {
        const response = await fetch(`/api/admin/dashboard?resource=${resource}`, {
          headers: { Authorization: `Bearer ${token.trim()}` },
          cache: 'no-store',
        });
        const body = await response.json().catch(() => ({}));
        if (!response.ok) {
          const message = typeof body.message === 'string' ? body.message : `HTTP ${response.status}`;
          throw new Error(`${labels[resource]}: ${message}`);
        }
        return [resource, body] as const;
      }));
      setData(Object.fromEntries(results));
      setActive('users');
      setUserBusy(true);
      setUserMessage('');
      try {
        const userResponse = await fetch('/api/admin/users?page=1&pageSize=20', {
          headers: { Authorization: `Bearer ${token.trim()}` },
          cache: 'no-store',
        });
        const userBody = await userResponse.json().catch(() => ({}));
        if (!userResponse.ok) {
          throw new Error(typeof userBody.message === 'string' ? userBody.message : `HTTP ${userResponse.status}`);
        }
        setUsers(userBody as UserList);
        setUserPage(1);
      } catch (userCause) {
        setUsers(null);
        setUserMessage(userCause instanceof Error ? userCause.message : 'Imeshindikana kupakia orodha ya watumiaji.');
      } finally {
        setUserBusy(false);
      }
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Imeshindikana kupata takwimu.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  const loadUsers = useCallback(async (pageNumber = userPage) => {
    if (!token.trim()) {
      setError('Weka JWT access token kwanza.');
      return;
    }
    setUserBusy(true);
    setUserMessage('');
    try {
      const params = new URLSearchParams({ page: String(pageNumber), pageSize: '20' });
      if (userSearch.trim()) params.set('search', userSearch.trim());
      if (userStatus !== 'ALL') params.set('status', userStatus);
      const response = await fetch(`/api/admin/users?${params.toString()}`, {
        headers: { Authorization: `Bearer ${token.trim()}` }, cache: 'no-store',
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(typeof body.message === 'string' ? body.message : `HTTP ${response.status}`);
      setUsers(body as UserList);
      setUserPage(pageNumber);
    } catch (cause) {
      setUserMessage(cause instanceof Error ? cause.message : 'Imeshindikana kupata watumiaji.');
    } finally {
      setUserBusy(false);
    }
  }, [token, userPage, userSearch, userStatus]);

  const updateUserStatus = useCallback(async (user: AdminUser) => {
    const nextStatus = user.status === 'ACTIVE' ? 'SUSPENDED' : 'ACTIVE';
    const action = nextStatus === 'SUSPENDED' ? 'kusimamisha' : 'kurejesha';
    if (!window.confirm(`Una uhakika unataka ${action} akaunti ya ${user.email}?`)) return;
    setUserBusy(true);
    setUserMessage('');
    try {
      const response = await fetch(`/api/admin/users/${encodeURIComponent(user.id)}/status`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token.trim()}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ status: nextStatus }),
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(typeof body.message === 'string' ? body.message : `HTTP ${response.status}`);
      setUserMessage(nextStatus === 'SUSPENDED' ? 'Akaunti imesimamishwa na sessions zake zimebatilishwa.' : 'Akaunti imerejeshwa.');
      await loadUsers(userPage);
    } catch (cause) {
      setUserMessage(cause instanceof Error ? cause.message : 'Imeshindikana kubadilisha hali ya akaunti.');
    } finally {
      setUserBusy(false);
    }
  }, [token, loadUsers, userPage]);

  const overview = data.overview as DashboardData | undefined;
  const activeData = data[active];

  return (
    <main className="winna-admin">
      <style>{`
        * { box-sizing: border-box; }
        .winna-admin { min-height: 100vh; padding: 32px; color: #edf2ff; background: #080d19; font-family: Arial, sans-serif; }
        .admin-shell { max-width: 1180px; margin: 0 auto; }
        .admin-top { display:flex; justify-content:space-between; align-items:center; gap:16px; flex-wrap:wrap; margin-bottom:28px; }
        .admin-brand { display:flex; align-items:center; gap:12px; }
        .admin-mark { width:42px; height:42px; display:grid; place-items:center; border-radius:13px; color:#07111f; font-weight:900; background:linear-gradient(135deg,#20bfff,#8b5cf6); }
        .admin-kicker { color:#8b9ab5; font-size:12px; letter-spacing:2px; text-transform:uppercase; }
        .admin-title { margin:4px 0 0; font-size:27px; }
        .admin-panel { background:#111a2b; border:1px solid #23314a; border-radius:16px; padding:20px; }
        .admin-auth { display:flex; gap:10px; flex-wrap:wrap; align-items:end; }
        .admin-field { flex:1; min-width:230px; }
        .admin-field label { display:block; color:#9eabc2; font-size:13px; margin-bottom:8px; }
        .admin-field input { width:100%; padding:13px 14px; border-radius:10px; border:1px solid #33435f; background:#0a1221; color:#fff; outline:none; }
        .admin-button { border:0; border-radius:10px; padding:13px 18px; color:#06101c; font-weight:700; background:#20bfff; cursor:pointer; }
        .admin-button:disabled { opacity:.55; cursor:wait; }
        .admin-error { color:#ff9a9a; margin:14px 0 0; font-size:14px; }
        .admin-note { color:#8f9db5; font-size:12px; margin-top:10px; line-height:1.5; }
        .admin-grid { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:14px; margin:22px 0; }
        .admin-stat { background:#111a2b; border:1px solid #23314a; border-radius:15px; padding:18px; min-height:112px; }
        .admin-stat span { color:#9eabc2; font-size:13px; }
        .admin-stat strong { display:block; font-size:28px; margin-top:13px; }
        .admin-nav { display:flex; gap:8px; flex-wrap:wrap; margin:22px 0 14px; }
        .admin-tab { border:1px solid #2b3a55; background:#111a2b; color:#bdc9dd; padding:10px 15px; border-radius:10px; cursor:pointer; }
        .admin-tab[aria-pressed="true"] { color:#07111f; background:#20bfff; border-color:#20bfff; font-weight:700; }
        .admin-detail { overflow:auto; }
        .admin-detail pre { white-space:pre-wrap; overflow-wrap:anywhere; color:#c8d4e8; font-size:13px; line-height:1.6; }
        .admin-status { color:#aebbd0; font-size:13px; }
        .users-toolbar { display:flex; gap:10px; flex-wrap:wrap; margin:14px 0; }
        .users-toolbar input,.users-toolbar select { background:#0a1221; color:#edf2ff; border:1px solid #33435f; border-radius:9px; padding:11px 12px; }
        .users-toolbar input { flex:1; min-width:190px; }
        .users-table { width:100%; border-collapse:collapse; min-width:760px; font-size:13px; }
        .users-table th,.users-table td { padding:12px 10px; border-bottom:1px solid #263650; text-align:left; vertical-align:middle; }
        .users-table th { color:#9eabc2; font-weight:600; }
        .user-action { border:1px solid #42516c; border-radius:8px; background:#17243a; color:#dce8fa; padding:8px 10px; cursor:pointer; }
        .user-action:disabled { opacity:.5; cursor:wait; }
        .users-paging { display:flex; justify-content:space-between; align-items:center; gap:10px; margin-top:14px; color:#9eabc2; font-size:13px; }
        @media(max-width:760px) { .winna-admin { padding:18px; } .admin-grid { grid-template-columns:repeat(2,minmax(0,1fr)); } .admin-title { font-size:23px; } }
        @media(max-width:420px) { .admin-grid { grid-template-columns:1fr 1fr; gap:9px; } .admin-stat { padding:13px; } .admin-stat strong { font-size:23px; } }
      `}</style>

      <div className="admin-shell">
        <header className="admin-top">
          <div className="admin-brand">
            <div className="admin-mark">N</div>
            <div>
              <div className="admin-kicker">WINNA • CONTROL CENTER</div>
              <h1 className="admin-title">Admin Dashboard</h1>
            </div>
          </div>
          <span className="admin-status">Access: PLATFORM_OWNER</span>
        </header>

        <section className="admin-panel">
          <div className="admin-auth">
            <div className="admin-field">
              <label htmlFor="admin-token">JWT access token</label>
              <input id="admin-token" type="password" autoComplete="off" value={token}
                onChange={(event) => setToken(event.target.value)}
                placeholder="Bandika token ya muda hapa" />
            </div>
            <button className="admin-button" onClick={loadDashboard} disabled={loading}>
              {loading ? 'Inapakia…' : 'Pakia takwimu'}
            </button>
          </div>
          <p className="admin-note">Token inatumika kwenye kumbukumbu ya ukurasa huu pekee; haihifadhiwi kwenye local storage. Tumia kifaa salama na usishiriki token.</p>
          {error && <p className="admin-error" role="alert">{error}</p>}
        </section>

        <section className="admin-grid" aria-label="Takwimu kuu">
          <div className="admin-stat"><span>Watumiaji wote</span><strong>{number(overview?.users?.total)}</strong></div>
          <div className="admin-stat"><span>Watumiaji hai</span><strong>{number(overview?.users?.active)}</strong></div>
          <div className="admin-stat"><span>Maudhui yote</span><strong>{number(overview?.content?.total)}</strong></div>
          <div className="admin-stat"><span>Ripoti wazi</span><strong>{number(overview?.moderation?.openReports)}</strong></div>
          <div className="admin-stat"><span>Usajili siku 30</span><strong>{number(overview?.users?.newLast30Days)}</strong></div>
          <div className="admin-stat"><span>Maudhui yaliyochapishwa</span><strong>{number(overview?.content?.published)}</strong></div>
          <div className="admin-stat"><span>Media inasubiri</span><strong>{number(overview?.media?.awaitingProcessing)}</strong></div>
          <div className="admin-stat"><span>Matukio ya usalama / siku 30</span><strong>{number(overview?.security?.auditEventsLast30Days)}</strong></div>
        </section>

        <nav className="admin-nav" aria-label="Sehemu za dashboard">
          {resources.map((resource) => (
            <button key={resource} className="admin-tab" aria-pressed={active === resource}
              onClick={() => setActive(resource)}>{labels[resource]}</button>
          ))}
        </nav>

        {active === 'users' ? (
          <section className="admin-panel admin-detail">
            <h2>Usimamizi wa Watumiaji</h2>
            <div className="users-toolbar">
              <input aria-label="Tafuta mtumiaji" value={userSearch} onChange={(event) => setUserSearch(event.target.value)} placeholder="Tafuta kwa jina, username au email" />
              <select aria-label="Chuja kwa hali" value={userStatus} onChange={(event) => setUserStatus(event.target.value)}>
                <option value="ALL">Hali zote</option>
                <option value="ACTIVE">ACTIVE</option>
                <option value="SUSPENDED">SUSPENDED</option>
              </select>
              <button className="admin-button" disabled={userBusy || loading} onClick={() => loadUsers(1)}>Tafuta</button>
            </div>
            {userMessage && <p className="admin-status" role="status">{userMessage}</p>}
            <div style={{ overflowX: 'auto' }}>
              <table className="users-table">
                <thead><tr><th>Mtumiaji</th><th>Email</th><th>Aina</th><th>Hali</th><th>Majukumu</th><th>Alijiunga</th><th>Kitendo</th></tr></thead>
                <tbody>
                  {(users?.items ?? []).map((user) => (
                    <tr key={user.id}>
                      <td>{user.profile?.displayName || '—'}<br /><span className="admin-note">@{user.profile?.username || '—'}</span></td>
                      <td>{user.email}</td>
                      <td>{user.profile?.accountType || '—'}</td>
                      <td>{user.status}</td>
                      <td>{user.roles.join(', ') || '—'}</td>
                      <td>{new Date(user.createdAt).toLocaleDateString()}</td>
                      <td>{user.status === 'ACTIVE' || user.status === 'SUSPENDED' ? (
                        <button className="user-action" disabled={userBusy} onClick={() => updateUserStatus(user)}>
                          {user.status === 'ACTIVE' ? 'Simamisha' : 'Rejesha'}
                        </button>
                      ) : '—'}</td>
                    </tr>
                  ))}
                  {users && users.items.length === 0 && <tr><td colSpan={7}>Hakuna watumiaji waliopatikana.</td></tr>}
                  {!users && <tr><td colSpan={7}>Tumia kitufe cha “Tafuta” kupakia orodha ya watumiaji.</td></tr>}
                </tbody>
              </table>
            </div>
            {users?.pagination && <div className="users-paging">
              <span>Jumla: {number(users.pagination.total)} • Ukurasa {users.pagination.page} / {Math.max(users.pagination.totalPages, 1)}</span>
              <div style={{ display:'flex', gap:8 }}>
                <button className="user-action" disabled={userBusy || userPage <= 1} onClick={() => loadUsers(userPage - 1)}>Iliyopita</button>
                <button className="user-action" disabled={userBusy || userPage >= users.pagination.totalPages} onClick={() => loadUsers(userPage + 1)}>Inayofuata</button>
              </div>
            </div>}
          </section>
        ) : (
        <section className="admin-panel admin-detail">
          <h2>{labels[active]}</h2>
          {active === 'overview' && overview?.advertising && (
            <p className="admin-status">Advertising Engine: {overview.advertising.status}. Kampeni: {number(overview.advertising.campaigns?.total)} • Zinasubiri ukaguzi: {number(overview.advertising.campaigns?.pendingReview)} • Active: {number(overview.advertising.campaigns?.active)} • Delivery: {overview.advertising.delivery} • Billing: {overview.advertising.billing}</p>
          )}
          <pre>{activeData ? JSON.stringify(activeData, null, 2) : 'Ingiza token na bonyeza “Pakia takwimu” ili kuona taarifa.'}</pre>
          {overview?.generatedAt && <p className="admin-note">Imetengenezwa: {new Date(overview.generatedAt).toLocaleString()}</p>}
        </section>
        )}
      </div>
    </main>
  );
}
