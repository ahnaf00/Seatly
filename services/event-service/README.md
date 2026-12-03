# event-service

**Purpose:** Show available seats and enforce one active hold or sale per event seat.

**Owns:** `events_db` in PostgreSQL 16, including venues, events, seats, and holds.

**Talks to:** Serves event reads to the UI and generator, and hold operations to booking and its relay.

**Tech:** PHP 8.3 with Laravel (Laravel version TBD).

**Status:** Not started — planned for Week 1 local booking demonstration.

**Requirements:** FR-EVT-01 through FR-EVT-07, FR-CMN-01 through FR-CMN-07.
