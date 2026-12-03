# ticket-worker

**Purpose:** Issue one stable ticket per confirmed booking and render its QR code on lookup.

**Owns:** Ticket records in Redis 7.

**Talks to:** Consumes booking confirmations from Redis Streams and serves private ticket lookups to booking.

**Tech:** Python 3.12 and Redis 7 Streams.

**Status:** Not started — planned for Week 1 local booking demonstration.

**Requirements:** FR-TKT-01 through FR-TKT-07, FR-CMN-01 through FR-CMN-07.
