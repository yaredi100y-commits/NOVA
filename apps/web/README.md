# WINNA Web

Next.js 15 web application with localized routes (English, Swahili, French, Spanish and Arabic).

## Admin dashboard

The Platform Owner dashboard is available at `/[locale]/admin` (for example, `/en/admin`).

- Requires a JWT access token for an account with the `PLATFORM_OWNER` role.
- The token is held in page memory only and is not written to local storage.
- Dashboard requests are proxied through `/api/admin/dashboard`; the browser does not call the API origin directly.
- Configure the server-side environment variable `WINNA_API_URL` to the base URL of the deployed WINNA API (for example, `https://api.your-domain.tld`).
- The proxy only permits the four read-only dashboard resources: overview, users, content and moderation.
- The API remains the authorization authority. The web page does not grant roles or bypass API guards.

Do not commit access tokens, API secrets or production credentials. Use HTTPS in deployed environments.
