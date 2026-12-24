# 0004 — Images, scan gate and release by digest

**Version 1.1 · 24 December 2026**

**Status:** Accepted. Decided 8 December 2026 (#660601), recorded 14 December 2026 (#660611). This is DR-2 in the technical specification.

## Context

Seatly releases five service images. A release must run the same bytes that were tested, and an image with a known serious vulnerability must not reach DEV or PROD. A tag alone cannot prove this, because a tag can be moved to another image. A rebuild cannot prove it either, because base images and Alpine packages change between builds.

## Decision

- **Build once:** Jenkins builds each image once, after the tests pass. Later stages use that image and never rebuild it.
- **Scan before publishing:** Trivy scans all five application images before any of them is pushed. One unapproved Critical or High finding stops the pipeline.
- **Fix first:** the normal answer to a finding is a patched package or another base image. An exception needs a complete record in `infra/vagrant/jenkins/triage.json`, with an owner, due date, exposure and compensating control. It stops working after its due date.
- **Release by digest:** DEV and PROD manifests name each image by its SHA-256 digest. The copy from the DEV registry to ECR keeps the digest, and the script checks that both sides match.
- **Tags are labels:** a `v1.0.x` tag selects the commit to release. Jenkins refuses a tag that points to a different commit.

## Alternatives considered

- **Deploy by tag:** tags are easier to read, but they do not identify a tested build.
- **Build again for PROD:** PROD would need no copy from DEV, but it would run an image that nobody tested.
- **ECR basic scan:** it needs no extra tool, but it runs after the push, so it cannot stop a bad image before publishing.
- **Grype:** it is a similar scanner. Trivy was chosen because it covers operating system and language packages in one command with clear exit codes.

## Consequences

- A new public vulnerability can block a build even when the Seatly code did not change. The release waits for a fix or an approved exception.
- The gate checks only Critical and High findings at build time. An image that is already running is not scanned again until the next build.
- The release scripts must record and compare digests, which is more work than using tags.

## Evidence

- **Test gate:** on 14 December, a deliberate failing test (`346e47b`) stopped the demonstration job. The build and all later stages were skipped.
- **Scan gate:** on 14 December, the seatly-web image without its package patches (`db6e01d`) was blocked with 33 findings, 5 Critical and 28 High. Neither commit has an image in the DEV registry.
- **Triage:** `seatly-dev` build 2 on 8 December found 87 findings: 33 in seatly-web and 54 in ticket-worker. Patched packages fixed the first group and a change from Debian to Alpine fixed the second. No exception was approved.
- **Identity:** The v1.0.4 check matched all five application digests. Jenkins build 70 deployed v1.0.14 (`419c200`) manually with owner approval on 23 December 2026 at 16:08 Dhaka (10:08 UTC). The five application digests matched DEV. [Document 09](../09-release-declaration.md#versions-and-digests-in-prod) lists the eight shared digests, PROD-only Alloy and the separate scheduled exporter.

The logs and the triage table are on ticket #660611.
