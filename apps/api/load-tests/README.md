# NOVA registration load test

This k6 scenario sends one registration request from each virtual user, with 1,000 virtual users by default. It is designed to test a near-simultaneous signup burst, not sustained traffic or a million concurrent sessions.

## Safety requirements

- Run only against an isolated staging/load-test environment that you own.
- Do not point this test at production.
- Configure SMTP and the transactional-email worker so registration requests can enqueue verification messages.
- Use a dedicated test database and Redis namespace.
- Each successful request creates a pending test account. Clean up the isolated test dataset after collecting results.
- Ensure the load generator has enough CPU/network capacity; otherwise the generator itself may become the bottleneck.

## Run

Install k6 on the load-generator machine, then run from the repository root:

```bash
API_BASE_URL=https://staging-api.example.test/api/v1 \
VUS=1000 \
RUN_ID=signup-burst-001 \
k6 run apps/api/load-tests/register-1000.js
```

For a local isolated Compose environment, use:

```bash
API_BASE_URL=http://127.0.0.1:3000/api/v1 VUS=1000 RUN_ID=local-burst-001 k6 run apps/api/load-tests/register-1000.js
```

The default scenario uses one iteration per VU, producing 1,000 unique registrations. It targets the registration route's configured 1,200 requests/IP/minute limit. If a load generator uses multiple source IPs, rate-limit behavior will differ.

## Acceptance targets

The script reports HTTP failure rate, successful registration rate, and registration latency. Initial targets are:
- At least 99% successful HTTP registrations.
- Less than 1% HTTP request failures.
- Registration p95 latency below 5 seconds.

These are test targets, not claims about current NOVA capacity. Record API replica count, Prisma pool limit, PostgreSQL CPU/memory, PostgreSQL active connections, Redis latency, load-generator resources, and k6 summary with every run. If a threshold fails, inspect those metrics before increasing replicas or pool sizes.

A successful 1,000-registration burst does not prove support for one million concurrent users. That requires separate staged tests for authenticated reads, writes, feeds, media traffic, and mixed workloads.
