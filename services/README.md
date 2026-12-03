# Business services

**Purpose:** Handle seat inventory, checkout, mock payments, and ticket issuance.

**Owns:** Each service owns the records described in its README.

**Talks to:** Customer UI, PostgreSQL, and Redis through the services below.

**Tech:** PHP 8.3, Node.js 22, Python 3.12, PostgreSQL 16, and Redis 7.

Event, payment, booking, and ticket issuance are implemented locally through Checkpoint 1. Publishing booking confirmations to Redis is manual until the booking relay is added.

**Requirements:** C-01, FR-CMN-01 through FR-CMN-07.

- [event-service/](event-service/) Events, seats, and holds.
- [booking-service/](booking-service/) Reservations, checkout, and the booking relay.
- [payment-service/](payment-service/) Mock charges and voids, implemented locally in Step 3.
- [ticket-worker/](ticket-worker/) Background ticket issuance and lookup.

Add one folder per independently deployable business service, with its own README and tests.
