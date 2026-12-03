# WINNA Platform Architecture

This directory contains the platform architecture and mandatory engineering requirements for WINNA.

## Required engineering standard

Read and apply [Engineering Standards](./engineering-standards.md) to every feature and service. The standard covers:

- Frontend, backend, database boundaries
- Authentication, authorization, OAuth and secure sessions
- REST APIs, HTTPS, WebSockets, webhook verification and API gateway decisions
- Hosting, Docker, Kubernetes adoption criteria, backups and rollback
- CI/CD, automated testing and release controls
- PostgreSQL indexing, migrations, object storage and media delivery
- Caching, performance analysis, horizontal and vertical scaling
- Error handling, error tracking, observability and incident response
- Privacy Policy, Terms of Use, Refund Policy and cost effectiveness

## Architecture rule

Start with the existing modular application, PostgreSQL, background workers, Redis and container-based deployment. Add distributed components such as Kubernetes, a separate API gateway or additional services only when measured traffic, availability, security or operational needs justify them.

A feature is not considered production-ready merely because its screen is complete. Apply the Definition of Done in the engineering standard, including authorization tests, privacy review, error states, CI checks, staging verification, operational visibility and rollback planning.

## Current implementation boundary

The repository contains application and infrastructure code, but a successful CI build does not mean the production platform is deployed. Hosting, production domain/TLS, managed database and object-storage credentials, secret configuration, migrations and staging verification must be completed before live service claims can be made.
