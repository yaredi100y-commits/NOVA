# WINNA registration load test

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

These are test targets, not claims about current WINNA capacity. Record API replica count, Prisma pool limit, PostgreSQL CPU/memory, PostgreSQL active connections, Redis latency, load-generator resources, and k6 summary with every run. If a threshold fails, inspect those metrics before increasing replicas or pool sizes.

A successful 1,000-registration burst does not prove support for one million concurrent users. That requires separate staged tests for authenticated reads, writes, feeds, media traffic, and mixed workloads.


## Sustained capacity profiles

`capacity-baseline.js` adds a staged, sustained virtual-user profile for the API ingress and process health endpoint. It is separate from the registration burst test above.

Profiles:
- `smoke`: 10–25 VUs to validate the path.
- `staging`: ramps through 100, 500, 1,000 and 2,500 VUs.
- `one_million`: distributed-test plan ramping through 10k, 50k, 100k, 250k, 500k and 1,000,000 VUs. It refuses to start unless `CONFIRM_DISTRIBUTED=YES` is set.

Run a local smoke test:

```bash
k6 run -e PROFILE=smoke \
  -e API_BASE_URL=http://127.0.0.1:8080/api/v1 \
  apps/api/load-tests/capacity-baseline.js
```

Run the staging profile only against an isolated staging environment:

```bash
k6 run -e PROFILE=staging \
  -e API_BASE_URL=https://staging.example.test/api/v1 \
  apps/api/load-tests/capacity-baseline.js
```

The default endpoint is `GET /health/live`. Set `HEALTH_PATH=health/ready` to measure database/cache readiness separately; do not use readiness checks as the main user-traffic workload because each request intentionally queries PostgreSQL and Redis.

### One-million-VU profile

Do not run this profile from a phone, laptop, or single k6 process. Use a distributed k6/Grafana Cloud k6 or Kubernetes-based load-generator fleet, and provision a dedicated staging environment with explicit spending limits and a stop procedure.

```bash
k6 run -e PROFILE=one_million \
  -e CONFIRM_DISTRIBUTED=YES \
  -e THINK_TIME_SECONDS=10 \
  -e API_BASE_URL=https://staging.example.test/api/v1 \
  apps/api/load-tests/capacity-baseline.js
```

At 1,000,000 VUs and 10 seconds of think time, this simple health-check workload can still generate roughly 100,000 requests/second. Tune think time and workload mix to observed product behaviour. A VU is an active test execution, not a registered account or proof of a million real users.

The one-million profile is a test plan, not evidence that WINNA currently supports one million concurrent users. Do not start it until generator fleet sizing, database connection budgets, Redis capacity, network egress, observability retention, and rollback/stop procedures are reviewed.

For every run record the commit SHA, image digests, test region, generator count/sizes, VU ramp, think time, request rate, p50/p95/p99 latency, error rate, API CPU/memory/replica count, PostgreSQL connections/latency/locks, Redis CPU/memory/latency, BullMQ backlog/throughput, and Nginx upstream errors.

A passing health-endpoint test measures ingress/process capacity only. Production readiness also needs representative authenticated read/write, feed, search, upload, media-processing, and advertising workloads with realistic test data. Stop the test if latency/error thresholds fail or infrastructure approaches its resource limits.
