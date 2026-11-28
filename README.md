# NOVA

NOVA is a global entertainment and information platform for Android, iOS, and the web.

## Product areas

- Home: a mixed content feed
- Watch: short- and long-form video
- Discover: news, articles, and search
- Listen: podcasts and audio
- Community: profiles, follows, comments, and reactions
- Creator Studio: publishing, scheduling, analytics, and sponsorship tools
- Profile: account settings, privacy, saved content, and subscriptions

## Technology direction

- Mobile: Flutter (Android and iOS)
- Web: Next.js and TypeScript
- API: NestJS and TypeScript
- Database: PostgreSQL
- Supporting infrastructure: Redis, object storage, background workers, media processing, and CDN

## Architecture principles

NOVA will begin as a modular monolith with independently scalable background workers. The system will use documented APIs, automated testing, CI/CD, observability, secure secrets management, and regular backups.

## Advertising and monetization

Advertising is the primary monetization stream, supported by NOVA-managed direct campaigns and suitable advertising-network integrations. Premium subscriptions and other commercial services are secondary.

Advertising must enforce consent, age-appropriate eligibility, brand safety, frequency limits, budget controls, fraud prevention, and transparent financial reporting. NOVA will not use behavioral ad profiling for users under 18; contextual advertising must comply with applicable laws and platform policies.

## Development status

This repository is the starting point for the NOVA engineering project. Product specifications and backlog items will be implemented incrementally and verified through tests and staging deployments.

## Security

Never commit passwords, API keys, access tokens, signing keys, or production secrets. Use environment variables and a managed secrets store. Report security issues privately to the project maintainers.
