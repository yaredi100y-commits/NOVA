# WINNA Engineering Standards

**Status:** Required project-wide engineering standard  
**Applies to:** Android, iOS, Web, API, workers, data platform, infrastructure, and operations

These standards apply throughout WINNA development. A feature is not complete merely because its UI works; its security, reliability, performance, operational, legal, and cost requirements must also be addressed.

## 1. Frontend, backend, and database
- Keep clear boundaries between presentation, application/business logic, API contracts, and persistence.
- Use typed, versioned API contracts and validate all untrusted input on the server.
- Enforce authorization on the server for every protected operation; never rely on hiding client UI.
- Use database migrations, foreign keys, constraints, transactions, and documented ownership of data.
- Keep secrets and privileged credentials out of client applications.

**Acceptance checks:** API contract documented; input validation and access-control tests pass; migrations apply cleanly; error/loading/empty states are handled.

## 2. Authentication, authorization, and OAuth
- Implement secure authentication, session lifecycle, account recovery, and logout/revocation.
- Apply least-privilege role- and resource-based authorization.
- Use OAuth 2.0 / OpenID Connect only with vetted providers and secure redirect/state/PKCE handling where applicable.
- Store passwords using a modern adaptive password hash; never store plaintext passwords.
- Protect sensitive actions with re-authentication or step-up verification where appropriate.
- Design privacy and age-appropriate safeguards into identity and advertising eligibility. Do not behaviorally profile users under 18 for advertising.

**Acceptance checks:** positive and negative auth tests; cross-account access tests; token/session expiry and revocation tests; OAuth state/redirect validation.

## 3. API integration, gateway, and communication
- Publish versioned REST APIs with OpenAPI documentation; use WebSockets only for real-time use cases.
- Use HTTPS in every production environment. Do not transmit credentials or sensitive data over plain HTTP.
- Authenticate and authorize WebSocket connections and re-check permissions for sensitive events.
- Make webhook receivers signature-verified, replay-resistant, idempotent, and tolerant of retries.
- Apply timeouts, bounded retries with backoff, rate limits, request-size limits, and correlation IDs.
- Introduce an API gateway when routing, centralized policy, rate limiting, or service boundaries justify it; avoid unnecessary complexity early.

**Acceptance checks:** contract/integration tests; webhook signature and replay tests; rate-limit tests; TLS verification; documented error responses.

## 4. Hosting, Docker, and Kubernetes
- Keep development, staging, and production environments separate.
- Containerize services with reproducible Docker builds, non-root runtime users where possible, health checks, and minimal base images.
- Store secrets in environment-specific secret management, never in Git.
- Use managed hosting/services where they reduce operational risk and total cost.
- Start with a simple deployable architecture. Adopt Kubernetes only when scale, availability, team capability, and operational economics justify its complexity.
- Define backup, restore, disaster-recovery, and rollback procedures.

**Acceptance checks:** repeatable container build; health/readiness checks; staging deployment; verified backup restoration; documented rollback.

## 5. CI/CD
- Run formatting, linting, type checks, unit tests, integration tests, and security/dependency checks on pull requests.
- Build immutable artifacts and promote the same artifact through environments.
- Require review and protected-branch checks for production-bound changes.
- Use least-privilege CI credentials and short-lived credentials where supported.
- Keep deployment logs and provide a rollback path.

**Acceptance checks:** pipeline passes from a clean checkout; failed tests block release; deployment and rollback procedures are tested.

## 6. Database, indexing, and object storage
- Use PostgreSQL constraints and indexes based on real query patterns; avoid indiscriminate indexing.
- Review slow queries with query plans and measure index write/storage overhead.
- Use migrations that are reviewable and safe to deploy; plan backward-compatible schema changes.
- Store large media and files in object storage, not as database blobs; use signed, expiring access URLs where appropriate.
- Apply upload validation, size/type limits, malware/content scanning where appropriate, and lifecycle/retention policies.
- Partition or move high-volume event data to an appropriate analytics/event store as volume requires.

**Acceptance checks:** migration tests; critical query plans reviewed; access-control tests for files; backup/restore and retention tests.

## 7. Performance, caching, and scaling
- Establish measurable service-level objectives and baseline latency/throughput before optimization.
- Use caching only with explicit TTL, invalidation, privacy, and consistency rules.
- Use horizontal scaling for stateless workloads where practical; use vertical scaling as a measured capacity option, not a substitute for architecture.
- Use queues and background workers for slow or bursty work.
- Run load, stress, and soak tests on critical paths; identify database, network, CPU, memory, and third-party bottlenecks.
- Protect the user experience; do not optimize ad impressions at the expense of safety, reliability, or usability.

**Acceptance checks:** documented performance budgets; representative load tests; cache invalidation tests; capacity and scaling plan.

## 8. Error handling and observability
- Return consistent, documented error shapes without leaking secrets, stack traces, or personal data.
- Track structured logs, metrics, traces, and exceptions with correlation IDs.
- Monitor availability, latency, error rates, queue lag, database health, and infrastructure saturation.
- Define alert thresholds, ownership, incident severity, and response procedures.
- Redact credentials and sensitive personal information from logs and telemetry.

**Acceptance checks:** errors are observable; alerts are tested; sensitive values are redacted; incident runbook exists.

## 9. Policies, privacy, and commercial integrity
- Publish and maintain a Privacy Policy, Terms of Use, and Refund Policy before relevant public launch or transactions.
- Explain data collection, purposes, retention, sharing, user rights, and advertising choices clearly.
- Apply age-appropriate content, privacy, and advertising rules in every region where WINNA operates.
- Make billing, refunds, subscriptions, advertiser charges, creator revenue shares, and adjustments auditable.
- Obtain qualified legal review for jurisdiction-specific requirements; this engineering document is not legal advice.

**Acceptance checks:** policy review completed; consent and preference flows tested; billing/refund scenarios tested; audit trail verified.

## 10. Cost effectiveness
- Track infrastructure, storage, bandwidth, media processing, observability, third-party API, and payment costs.
- Set budgets and alerts; review cost per active user, media minute, API request, and ad-supported session where useful.
- Apply quotas, lifecycle rules, compression/transcoding profiles, and caching based on measured needs.
- Evaluate build-versus-buy decisions using total cost of ownership, security, reliability, and vendor lock-in.
- Do not introduce expensive distributed infrastructure before workload evidence justifies it.

**Acceptance checks:** cost assumptions documented; budget alerts configured; recurring cost review scheduled; major architecture decisions include cost impact.

## 11. Definition of Done (mandatory for every feature)
A feature is complete only when all applicable items are satisfied:
1. Product behavior and UI states are implemented.
2. API contracts and database changes are documented.
3. Authentication and authorization are enforced and tested.
4. Validation, error handling, and privacy requirements are addressed.
5. Unit, integration, and relevant end-to-end tests pass.
6. Performance and cost impact are considered.
7. Logs, metrics, and operational ownership are in place.
8. Documentation and deployment/rollback notes are updated.
9. Staging verification is complete.
10. Security and trust/safety review is completed where applicable.

## 12. Architecture decision rule
Use a modular monolith and managed infrastructure first. Split services, introduce a gateway, add Kubernetes, or adopt more complex event infrastructure only when measurable product, scale, reliability, security, or team needs justify the change. Record material choices and trade-offs in docs/decisions/.

---
These standards are living engineering requirements and must be reviewed as WINNA's product scope, regions, traffic, and legal obligations evolve.
