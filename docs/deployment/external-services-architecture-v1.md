# WINNA External Services Architecture (v1)

## Status and scope

This document records the approved external-services architecture for WINNA. It is a design and repository-planning change only: it does not create accounts, purchase services, provision infrastructure, expose credentials, or deploy workloads.

Approved services:
- Cloudflare: authoritative DNS, TLS edge, CDN and applicable security controls.
- Cloudflare R2: S3-compatible object storage for user media.
- PostgreSQL with Prisma: primary relational database and ORM.
- Redis: cache and BullMQ queue backend.
- Firebase Cloud Messaging (FCM) and Apple Push Notification service (APNs): mobile push delivery.
- Resend: transactional email delivery.

OVHcloud is the preferred first-choice hosting provider for WINNA, subject to a later region, pricing, capacity and latency review. This is an architecture decision only: no account, plan, cluster or server is purchased or provisioned. Hetzner remains an alternative candidate; AWS remains a possible option if later requirements justify its additional operational complexity.

## Target topology

```text
WINNA Flutter clients (Android / iOS / Web)
             |
             v
Cloudflare DNS / TLS edge / CDN / security
             |
             v
WINNA API (NestJS; containers on OVHcloud-managed Kubernetes, subject to final sizing/region review)
       |             |              |
       v             v              v
 PostgreSQL        Redis         Cloudflare R2
 (Prisma)       (cache/queues)   (private media bucket)
       |             |
       |             +--> background workers (BullMQ)
       |
       +--> migration job (Prisma migrate deploy)

API / notification worker --> FCM --> Android devices
                           --> APNs (directly or through FCM configuration) --> Apple devices
API email module --> Resend SMTP relay or supported Resend API integration
```

## Hosting provider decision: OVHcloud

- Use OVHcloud as the preferred first-choice infrastructure provider for the initial hosting design.
- Evaluate OVHcloud Managed Kubernetes for independently scalable API and media-worker workloads; use separate node pools or workload classes where appropriate so video transcoding does not starve API capacity.
- Scale API replicas using measured CPU, memory and request/latency signals. Scale media workers using queue depth and processing latency, with explicit concurrency limits.
- Keep PostgreSQL and Redis on private networking with tested backup, restore, TLS and monitoring arrangements. Their hosting model and sizing must be selected after workload testing; do not assume Kubernetes autoscaling automatically scales database capacity.
- Confirm the best OVHcloud region for users in Tanzania using measured network latency, service availability, data-residency needs and total cost before provisioning.
- Review node autoscaling limits, quotas, load balancers, persistent storage, availability-zone support and recovery procedures against the selected OVHcloud product and region before production approval.
- Hetzner remains an alternative candidate; AWS is a possible later alternative if managed-service requirements justify its cost and operational complexity.

## Service responsibilities and integration boundaries

### Cloudflare
- Host the public DNS zone after the domain is selected.
- Terminate edge TLS and proxy only intended public HTTP(S) hostnames.
- Apply baseline WAF, rate limiting and DDoS controls appropriate to the chosen plan.
- Cache public, immutable media only when cache headers and access policy permit it.
- Do not cache authenticated API responses, private inbox data, account data, or signed/private media responses.

### Cloudflare R2
- Use a private bucket by default.
- Keep access keys on the server only; never ship R2 credentials in Flutter.
- Use the existing S3-compatible integration in the API and worker. Configure endpoint, bucket, region and credentials through environment variables.
- Prefer short-lived presigned upload/download URLs; validate ownership, content type, file size and upload completion on the API.
- Serve public media through a controlled CDN hostname only after an explicit public-media policy is implemented.
- Define lifecycle and retention rules for abandoned uploads and deleted content before production.

### PostgreSQL and Prisma
- PostgreSQL is the system of record. Google-hosted database products and Firestore are not part of this architecture.
- Prisma owns schema access and versioned migrations.
- Run `prisma migrate deploy` once as a release/deployment job before shifting API traffic; do not run migrations independently in every horizontally scaled API instance.
- Use TLS for remote database connections, unique credentials, least-privilege roles, connection pooling and tested backups.
- Keep database private; do not expose its port to the public internet.

### Redis
- Use Redis for cache and BullMQ queues, not as the authoritative store for account, financial or social records.
- Require authentication and TLS for remote production connections.
- Keep Redis private and define persistence/eviction policy according to queue durability requirements.
- Ensure worker concurrency and queue retry/dead-letter policies are bounded and observable.

### FCM and APNs
- FCM is the Android push transport.
- Apple push delivery requires valid APNs credentials and the correct iOS bundle identifier/capabilities. APNs credentials can be configured with Firebase when using FCM as the unified sender, or managed through a dedicated APNs sender; select one implementation before enabling production delivery.
- Store service credentials securely on the backend; never embed server credentials in the mobile application.
- Register device tokens only for authenticated/consented devices, support token rotation and invalid-token cleanup, and avoid sensitive message content in push payloads.

### Resend
- Use Resend for transactional messages: email verification, password reset, security notices and essential account messages.
- Configure a verified sending domain, SPF, DKIM and DMARC before production sending.
- The existing API uses Nodemailer SMTP settings; initially Resend SMTP can fit that boundary without replacing business logic. Keep SMTP host, port, username and password in secret configuration.
- Implement delivery failure handling, bounded retries and suppression/bounce handling. Do not log message bodies or credentials.

## Configuration mapping

Names below describe configuration intent. Confirm the exact names against the current API/worker implementation before adding production secrets.

| Concern | Configuration |
|---|---|
| API origin | `WINNA_API_BASE_URL` |
| PostgreSQL | `DATABASE_URL` with TLS required |
| Redis | `REDIS_URL` using TLS and authentication in production |
| R2 | `S3_ENDPOINT`, `S3_REGION`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_FORCE_PATH_STYLE` |
| Email via Resend SMTP | `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM` |
| Push | Firebase Admin credentials / workload identity and configured APNs credentials |
| Security | `JWT_ACCESS_SECRET`, `OTP_HASH_SECRET`, `EMAIL_QUEUE_ENCRYPTION_KEY` |

Never commit production values, private keys, service-account JSON, database URLs or API tokens.

## Deployment sequence

1. Confirm OVHcloud product, region, quotas, network design, domain and production sizing after cost and latency review.
2. Provision private networking, firewall rules, TLS, DNS and secret storage.
3. Provision PostgreSQL and Redis with TLS, backups, monitoring and restricted network access.
4. Create a private R2 bucket, scoped access keys and lifecycle policy.
5. Configure Resend domain authentication and test transactional email.
6. Configure Android FCM and iOS APNs credentials, app identifiers and token registration.
7. Build and scan the API/worker containers; run Prisma migrations as a one-off release job.
8. Deploy API and workers, verify liveness/readiness, queue processing, uploads, email and push.
9. Run load, restore, security and failure-recovery tests before production launch.

## Explicit non-goals for this phase

- No cloud account creation, purchases, domain registration or paid plan activation.
- No production credentials or real endpoints added to the repository.
- No LiveKit deployment yet.
- OVHcloud is the preferred provider in the design, but no region, plan, cluster, account or infrastructure has been selected or provisioned; final approval follows cost, latency, capacity and backup review.
- Hetzner remains an alternative candidate; no provider purchase or deployment is authorized in this phase.
- No claim that this architecture is production-ready until deployment and operational tests pass.

## Operational acceptance checklist

- [ ] DNS and TLS validated for each public hostname.
- [ ] Firewall exposes only required ports; database and Redis are private.
- [ ] Database backups run automatically and a restore drill succeeds.
- [ ] Migrations run once per release and rollback/forward-fix procedure is documented.
- [ ] R2 bucket is private; presigned URL expiry and authorization tests pass.
- [ ] Email domain SPF/DKIM/DMARC passes and bounce handling is verified.
- [ ] FCM Android and APNs iOS test notifications succeed.
- [ ] Queue retries, failed-job handling and worker concurrency are tested.
- [ ] Monitoring, alerting, log redaction and incident response are configured.
- [ ] Load and cost tests are completed for expected launch traffic.
