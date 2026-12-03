# booking-service

**Purpose:** Coordinate reservations and checkout so payment, seat confirmation, and booking status agree.

**Owns:** `bookings_db` in PostgreSQL 16, including reservations and the confirmation outbox.

**Talks to:** Serves the UI and generator. Calls event, payment, and ticket lookup. The same image runs `booking-relay`, which publishes confirmations to Redis Streams.

**Tech:** PHP 8.3 with Laravel (Laravel version TBD).

**Status:** Not started — planned for Week 1 local booking demonstration, with relay deployment by Week 2.

**Requirements:** FR-BKG-01 through FR-BKG-14, FR-CMN-01 through FR-CMN-07.
