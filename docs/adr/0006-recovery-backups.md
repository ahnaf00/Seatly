# 0006 — Recovery backups

**Status:** Proposed. Proposed in the technical specification (v1, design) as DR-5, recorded 18 December 2026 (#660629). Accepted after the verified isolated restore and the timed drills.

## Context

PROD runs on one node. A recovered booking must agree with its payment, seat and ticket. A readable backup file alone cannot show that those records agree.

## Decision

Use logical PostgreSQL backups plus Redis recovery data. Retain confirmation events in the booking database so the operator can republish them for confirmed bookings with missing tickets (`docs/srs/SRS.md:401`).

- The PROD host runs the backup at 17:30 Asia/Dhaka on weekdays, after traffic ends and before the 18:00 stop (`ops/recovery/README.md:17`).
- The script saves PostgreSQL roles without passwords, custom-format dumps of the event, booking and payment databases, and an archive of the Redis data volume (`ops/recovery/backup.sh:44`, `ops/recovery/README.md:20`, `ops/recovery/backup.sh:70`).
- The host uploads each set to private, versioned S3 storage. It requests AES-256 server-side encryption and uploads the checksums last to mark a complete set (`infra/terraform/prod/backup.tf:7`, `infra/terraform/modules/protected-bucket/main.tf:41`, `ops/recovery/backup.sh:106`, `docs/04-technical-specification.md:65`).
- The host keeps the two newest local sets. The SRS proposes 14 days for backups. The backup bucket has no automatic expiry configured on this branch (`ops/recovery/backup.sh:119`, `docs/srs/SRS.md:464`).

## Alternatives considered

- **EBS volume snapshots only.** A snapshot alone cannot prove that the booking IDs, totals, tickets and payments agree after an isolated restore (`docs/srs/SRS.md:579`).
- **RDS with automated backups.** The project allocation allows one EC2 instance and rules out RDS (`docs/srs/SRS.md:202`).

## Consequences

Losing the node interrupts service. With a successful backup each working day, bookings made since the last backup are at risk. A missed or unusable backup moves the recovery point further back.

The operator must verify the checksums, restore the databases and Redis in isolation, and compare the restored records with the manifest. The [restore outline](../../ops/recovery/README.md#restore-outline) gives the order. The drill results and the full rebuild procedure are planned for `docs/07-recovery.md` under D15-01 (#660625) and D16-01 (#660626).

## Evidence

- **Verified isolated restore.** To record on 21 December. D14-02 (#660624) calls for the backup time, checksum and a comparison of linked bookings, payments, seats and tickets.
- **Latest recovered booking.** To record on 21 December. For D14-02 (#660624), compare the newest restored confirmed booking ID and confirmation time with the manifest (`ops/recovery/backup.sh:85`).
- **Measured RPO/RTO.** To record on 22 and 23 December. For D15-01 (#660625), time the pod failure, database restart and node reboot. For D16-01 (#660626), time the full rebuild and restore through a fresh booking. Record the latest recovered transaction and elapsed recovery time for each drill.

The screenshots and logs are due on tickets #660624, #660625 and #660626 for Checkpoint 4.
