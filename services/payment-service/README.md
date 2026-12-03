# payment-service

**Purpose:** Process mock charges and voids exactly once across checkout retries.

**Owns:** `payments_db` in PostgreSQL 16, including the payment ledger.

**Talks to:** Handles internal requests from booking and its relay.

**Tech:** Node.js 22 with Express (Express version TBD).

**Status:** Not started — planned for Week 1 local booking demonstration.

**Requirements:** FR-PAY-01 through FR-PAY-05, FR-CMN-01 through FR-CMN-07.
