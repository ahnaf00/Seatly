# Backup and recovery

**Purpose:** Restore a verified booking after a failure and measure recovery time and data loss.

**Owns:** Backup sets, the restore script, verification queries, restore checks, and recovery drill procedures.

**Talks to:** PostgreSQL, Redis, the host upload timer, and the private S3 backup bucket.

**Tech:** PostgreSQL 16.11, Redis 7.4.7, AWS CLI v2, systemd, Amazon S3.

**Status:** Backup implemented - D8-02 (#660606). Restore script and checks passed on 21 December 2026 for D14-02 (#660624). Rebuild drill D16-01 (#660626) passed on 22 December 2026: full rebuild RTO 24 min 46 s and RPO 0.

**Requirements:** PLT-MH6-01 through PLT-MH6-04, PLT-MH7-07, DR-5.

## Daily backup

The PROD host runs `backup.sh` at 17:30 Asia/Dhaka on working days, after traffic ends and before the 18:00 stop. With the generator and application writes quiet, sequential captures cover the same business activity. The host uploads to the private, encrypted, versioned daily prefix and retains the two newest sets locally. The upload role has write-only object access. Pods hold no AWS credentials.

| File | Contents |
| --- | --- |
| `roles.sql` | Global role definitions without password hashes |
| `events_db.dump`, `bookings_db.dump`, `payments_db.dump` | PostgreSQL custom archives with owners and privileges |
| `redis-data.tar` | Redis data volume, including multipart AOF or RDB persistence |
| `manifest.txt` | Capture UTC, source namespace, revision, database names, booking summary, Redis entry count and sizes |
| `SHA256SUMS` | SHA-256 for the five data files and manifest, uploaded last to mark a complete set |

For a manual backup after traffic ends, run `sudo systemctl start seatly-backup.service` on the PROD host and inspect `sudo journalctl -u seatly-backup.service -n 20 --no-pager`. For a local backup rehearsal on the DEV VM:

```sh
sudo SEATLY_BACKUP_NAMESPACE=seatly-dev SEATLY_BACKUP_UPLOAD=0 SEATLY_BACKUP_DIR=/tmp/seatly-backup bash ops/recovery/backup.sh
```

## Isolated restore

1. The owner selects a complete, quiesced PROD set and supplies its dated prefix or a private local download. For S3 use a separate reader with `s3:GetObject` on objects in that prefix and, for discovery, `s3:ListBucket` constrained to that prefix. The script fetches seven exact keys. Keep the reader session in the environment.
2. Choose a dedicated non-PROD Linux host with private storage and space for the download, expanded databases, Redis files and verification projections. Use an unprivileged account. Put the PostgreSQL 16.11 server and client binaries (including `initdb` and `pg_ctl`), Redis 7.4.7 server and CLI, Bash, GNU utilities, tar and Python 3.9+ on PATH. S3 input also needs AWS CLI v2.
3. Set `SEATLY_RESTORE_ROOT` to a short, canonical absolute directory owned by that account with mode 0700. Use a fresh `drill-` name and explicitly pass `--target-isolated`. The script creates a new cluster and Redis directory beneath that name, disables TCP and uses local sockets under the private root. Service endpoints, PROD volumes and application workers have no role in this procedure.
4. From the repository root run one of the following. Replace the quoted placeholder with the full dated S3 prefix including its scheme. The first command verifies and retains the downloaded set. The second loads that exact copy. For an existing local set, use its directory with `--local` in both commands.

```sh
bash ops/recovery/restore.sh --s3 '<backup-prefix>' --target drill-download --target-isolated --verify-only
bash ops/recovery/restore.sh --local "$SEATLY_RESTORE_ROOT/drill-download/set" --target drill-load --target-isolated
```

A single load command with `--s3` also verifies before loading. It replays password-free roles into a cluster initialized with a separate drill administrator, restores each archive with its database owner, then loads Redis from the extracted AOF or RDB. The load copy omits the recorded grantor on role memberships because the isolated cluster has its own administrator. It keeps the memberships and their options and leaves the checksummed `roles.sql` unchanged. Private socket authentication suffices for inspection. For a subsequent service drill the owner supplies the authorized application credentials and preserved ticket signing key separately.

Verification projects IDs, states and amounts across the three databases and reads `ticket:<booking_id>` hashes from Redis. The SQL checks approved payments, sold holds, event and seat identity, tickets and retained confirmation events. It compares the recovered counts, confirmed amount, latest confirmed ID and timestamp with the manifest. A mismatch, orphan or missing verified booking fails the run. Keep the original set and failed target for diagnosis. Use a fresh name for a retry. If tickets need regeneration, preserve the mismatch evidence first, use the isolated booking republish workflow and worker with the preserved signing key, and record the replay boundary and separate post-replay verification.

### Result on 21 December 2026

| Check | Result |
| --- | --- |
| PROD backup | 05:53:06 UTC, manual start of the scheduled service |
| Checksums | 6 of 6 SHA-256 checks passed |
| Restored records | 21 confirmed bookings with 21 payments, 21 ledger entries, 21 seat holds, 21 tickets and 21 confirmation events |
| Amounts | Confirmed, approved and net ledger totals each came to SGD 51600 minor units |
| Link errors | 0 across all 9 checks |
| Latest confirmed booking | `51882a60-3307-4c08-9231-e2bfbec311ea` at 03:27:34.551707 UTC |
| Restore duration | 10 s, 08:58:10 to 08:58:20 UTC, including container start and stop |
| RPO at 08:58:11 UTC | Backup age 3 h 05 min, latest confirmation age 5 h 31 min, within the 9-hour target |

The owner restored the set in a container on the DEV VM with only loopback and no IPv4 routes. The pre-backup PROD count, total and latest booking from #660625 matched. Three later drill bookings totalling SGD 7200 minor units fell outside the set. The bucket has no expiry rule, and all copies together took under 1 MB (#660629).

## Redmine evidence

Attach the successful target's `result.txt` to #660624, with the backup object summary, the restore run log and the passed DEV rehearsal result. `result.txt` records the manifest UTC, checksum outcome and manifest digest, counts, amount sums, orphan checks and the latest verified booking, payment, hold, event, seat, ticket and confirmation message IDs. Both stores stop after verification and their private data directories remain available for inspection.

Trace **PLT-MH6-01** to the scheduled off-node set, its UTC and verified checksums. Trace **PLT-MH6-02** to the isolated target, agreement with the manifest and zero link errors. For **DR-5**, note the backup schedule and logical method, private storage, retained outbox boundary, source revision, restore start/end UTC and any replay. Use the latest verified confirmation time to measure RPO against the stated failure or drill reference time (target at most one scheduled working day). Record RTO from service loss to the first successful end-to-end probe during the service drill (proposed target 60 minutes). Label the restore duration separately. Keep dumps, Redis data, connection settings and credentials off the ticket.
