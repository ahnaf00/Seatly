# 0006 — Recovery backups

**Version 1.0 · 22 December 2026**

**Status:** Accepted 21 December 2026 (#660629). Proposed 18 December 2026 as DR-5 in the technical specification (v1, design).

## Context

PROD runs on one node. A recovered booking must agree with its payment, seat and ticket. A readable backup file alone cannot show that those records agree.

## Decision

Use logical PostgreSQL backups plus Redis recovery data. Retain confirmation events in the booking database so they can be republished for confirmed bookings with missing tickets. See `docs/srs/SRS.md`, “3.5 Booking service”, FR-BKG-13.

- The PROD host runs the backup at 17:30 Dhaka on working days, before the 18:00 stop.
- Each set contains PostgreSQL roles without passwords, custom-format dumps of the event, booking and payment databases, and an archive of the Redis data volume.
- The host keeps the two newest sets locally. It uploads each set to private, versioned S3 storage with AES-256 server-side encryption. It uploads the checksums last to mark the set complete. See `ops/recovery/README.md`, “Daily backup”, and the S3 upload in `ops/recovery/backup.sh`.

## Alternatives considered

- **EBS volume snapshots only.** A snapshot alone cannot show that the restored booking IDs, totals, tickets and payments agree. See `docs/srs/SRS.md`, “7.6 MH6 — Data safe, failures rehearsed (CP4)”.
- **RDS with automated backups.** The project allocation allows one EC2 instance and rules out RDS. See `docs/srs/SRS.md`, “2.5 Design and implementation constraints”.

## Consequences

Losing the node interrupts service. Bookings made since the last successful backup are at risk. A missed or unusable backup moves the recovery point further back.

The backup bucket has no expiry rule. Copies can remain beyond the proposed 14 days. See `docs/srs/SRS.md`, “5.3 Data classification and retention”, and `ops/recovery/README.md`, “Result on 21 December 2026”.

Recovery requires checksum verification, an isolated restore and a comparison with the manifest. The isolated cluster has its own administrator. Role replay omits the original grantor from the load copy and preserves the checksummed roles file. See `ops/recovery/README.md`, “Isolated restore”.

## Evidence

- **Isolated restore (#660624).** The 21 December PROD backup finished at 05:53:06 UTC. 6 of 6 checksums matched. The isolated restore took 10 s. It recovered 21 confirmed bookings, 21 payments and 21 tickets. The confirmed total was SGD 51600 minor units. All 9 linked-record checks passed with 0 problems. See `ops/recovery/README.md`, “Result on 21 December 2026”.
- **Latest recovered booking (#660624).** The backup was 3 h 05 min old. The latest restored confirmation was 5 h 31 min old, within the 9 h target. See `ops/recovery/README.md`, “Result on 21 December 2026”.
- **PROD drills (#660625).** On 21 December, service recovered in about 6 s after the pod kill and about 13 s after the database restart. The node reboot took about 89 s to recover, an upper bound because of a probe gap. Data loss was 0 s in each drill. No confirmed record was missing, extra or changed. The automatic certificate check after boot (NFR-AVL-03) remains unverified. See `docs/07-recovery.md`, “Evidence and results”.
- **DEV rehearsal (#660626).** The first run restored the records, but the script overwrote its baseline count and failed its final check. After the fix on 21 December, records matched after 55 s and a fresh booking had a ticket after 85 s. The one-off redeploy job passed its PROD dry run. See `docs/07-recovery.md`, “Rebuild evidence and results”.
- **Full PROD rebuild (#660626).** On 22 December the node was replaced and the backup taken just before the failure was restored. A fresh booking had its ticket 24 min 46 s after failure start, within the 60-minute target. Data loss was 0 and the confirmed records matched. See `docs/07-recovery.md`, “Rebuild evidence and results”.
