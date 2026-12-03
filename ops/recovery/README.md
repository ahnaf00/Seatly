# Backup and recovery

**Purpose:** Restore a verified booking after a failure and measure recovery time and data loss.

**Owns:** Backup sets, restore checks, and recovery drill procedures.

**Talks to:** PostgreSQL, Redis, the host upload timer, and the private S3 backup bucket.

**Tech:** PostgreSQL 16, Redis 7, and Amazon S3.

**Status:** Not started — planned for Week 2 off-node backups and Week 4 recovery drills.

**Requirements:** PLT-MH6-01 through PLT-MH6-04.
