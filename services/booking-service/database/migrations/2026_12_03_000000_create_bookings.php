<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration {
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
            CREATE TABLE bookings (
                id uuid PRIMARY KEY,
                event_id bigint NOT NULL,
                seat_id bigint NOT NULL,
                hold_id uuid NOT NULL,
                hold_expires_at timestamptz(6) NOT NULL,
                event_title text NOT NULL,
                event_starts_at timestamptz(6) NOT NULL,
                customer_name varchar(120) NOT NULL,
                customer_email varchar(254) NOT NULL,
                access_token_hash char(64) NOT NULL,
                amount_minor integer NOT NULL CHECK (amount_minor >= 0),
                currency char(3) NOT NULL,
                status text NOT NULL CHECK (status IN ('PENDING','CONFIRMED','FAILED','EXPIRED')),
                checkout_idempotency_key varchar(255) UNIQUE,
                checkout_request_hash char(64),
                payment_id uuid,
                payment_status text CHECK (payment_status IN ('APPROVED','DECLINED','VOIDED')),
                confirmed_at timestamptz(6),
                created_at timestamptz(6) NOT NULL DEFAULT now(),
                updated_at timestamptz(6) NOT NULL DEFAULT now()
            );
            CREATE INDEX bookings_updated_at_idx ON bookings(updated_at);
            CREATE INDEX bookings_expiry_idx ON bookings(status, hold_expires_at);
            CREATE TABLE outbox_events (
                id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                message_id uuid UNIQUE NOT NULL,
                booking_id uuid NOT NULL REFERENCES bookings(id),
                type text NOT NULL,
                schema_version integer NOT NULL,
                payload jsonb NOT NULL,
                attempts integer NOT NULL DEFAULT 0,
                published_at timestamptz(6),
                created_at timestamptz(6) NOT NULL DEFAULT now(),
                updated_at timestamptz(6) NOT NULL DEFAULT now(),
                UNIQUE (booking_id, type)
            );
            CREATE TABLE export_watermarks (
                job text PRIMARY KEY,
                last_updated_at timestamptz(6) NOT NULL,
                last_booking_id uuid NOT NULL,
                committed_at timestamptz(6) NOT NULL,
                created_at timestamptz(6) NOT NULL DEFAULT now(),
                updated_at timestamptz(6) NOT NULL DEFAULT now()
            );
        SQL);
    }

    public function down(): void
    {
        DB::statement('DROP TABLE export_watermarks, outbox_events, bookings');
    }
};
