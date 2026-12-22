# 0001 — PHP service production image

**Version 1.0 · 5 December 2026**

**Status:** Accepted

## Context

The event service needs separate public and management listeners, a predictable PHP worker pool, and a container that runs with a read-only root filesystem and all Linux capabilities dropped.

## Decision

Run nginx and PHP-FPM in one Linux AMD64 container under supervisord. All three processes use UID and GID 10001. nginx enforces the route allowlists for ports 8080 and 8081 and forwards accepted requests to a single loopback PHP-FPM pool. Supervisord stops the container if either service exits. Kubernetes can probe liveness and readiness on the management port.

## Alternatives considered

- Artisan serve provides the local development workflow. PHP-FPM provides a supervised, fixed-size pool for production.
- An nginx sidecar would allow the two components to be configured independently and require two images and coordinated configuration per pod.
- FrankenPHP and Laravel Octane could keep Laravel bootstrapped across requests. They would introduce a new runtime and require reviewing application state across requests.

## Consequences

The static pool starts four PHP workers per container and allows runtime tuning through `PHP_FPM_MAX_CHILDREN`. Idle workers, nginx, and supervisord all contribute to the memory baseline. Both listeners share worker capacity and one APCu segment, so management scrapes can read public request counters. Secrets come from runtime environment variables and temporary files live in `/tmp`.
