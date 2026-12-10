# Backup and recovery

**Purpose:** Restore a verified booking after a failure and measure recovery time and data loss.

**Owns:** Backup sets, restore checks, and recovery drill procedures.

**Talks to:** PostgreSQL, Redis, the host upload timer, and the private S3 backup bucket.

**Tech:** PostgreSQL 16.11, Redis 7.4.7, AWS CLI v2, systemd, Amazon S3.

**Status:** Backup implemented - D8-02 (#660606). Restore drills planned for Week 4 (D14-02, D16-01).

**Requirements:** PLT-MH6-01 through PLT-MH6-04, PLT-MH7-07.

## Daily backup

The PROD K3s host runs `backup.sh` as root at 17:30 Asia/Dhaka, Monday through Friday, after traffic ends and before the 18:00 stop. Each backup set contains:

- `roles.sql` with PostgreSQL role definitions. Role passwords are omitted and reapplied from SSM on restore.
- `events_db.dump`, `bookings_db.dump` and `payments_db.dump` in PostgreSQL custom format.
- `redis-data.tar` with the contents of the Redis data volume, including its persistence files.
- `manifest.txt` with the UTC timestamp, namespace, release revision, databases, booking counts, confirmed amount and latest confirmed booking, Redis entry count and data file sizes.
- `SHA256SUMS` with checksums for the other six files.

The host assumes `trainee-30248-seatly-role-backup` and uploads to the private bucket at `s3://trainee-30248-seatly-s3-backup/daily/<UTC timestamp>/`. It uploads `SHA256SUMS` last to mark a complete set. The host keeps the two newest sets in `/var/lib/seatly/backup`. Pods hold no AWS credentials.

For a manual run on the PROD host after traffic ends:

```sh
sudo systemctl start seatly-backup.service
sudo journalctl -u seatly-backup.service -n 20 --no-pager
```

For a local rehearsal in `seatly-dev`, run from the repository root on the DEV VM:

```sh
sudo SEATLY_BACKUP_NAMESPACE=seatly-dev SEATLY_BACKUP_UPLOAD=0 SEATLY_BACKUP_DIR=/tmp/seatly-backup bash ops/recovery/backup.sh
```

## Restore outline

The full restore drill is D14-02.

- Verify the downloaded set with `sha256sum --check SHA256SUMS`.
- Create the three databases on an isolated PostgreSQL instance.
- Apply `roles.sql` there and reset the role passwords from SSM.
- Run `pg_restore` for each dump against its matching database.
- Extract `redis-data.tar` into an empty Redis data volume before starting the isolated Redis instance.
- Compare booking counts, confirmed amount and the latest confirmed booking with `manifest.txt`.
