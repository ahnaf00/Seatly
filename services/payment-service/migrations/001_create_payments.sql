CREATE TABLE payments (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id uuid NOT NULL UNIQUE,
    idempotency_key text NOT NULL UNIQUE,
    amount_minor integer NOT NULL CHECK (amount_minor BETWEEN 1 AND 100000000),
    currency char(3) NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
    card_token text NOT NULL CHECK (card_token ~ '^tok_[a-z0-9_]{1,60}$'),
    status text NOT NULL CHECK (status IN ('APPROVED', 'DECLINED', 'VOIDED')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE ledger_entries (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    payment_id uuid NOT NULL REFERENCES payments (id),
    entry_type text NOT NULL CHECK (entry_type IN ('CHARGE', 'VOID')),
    amount_minor integer NOT NULL,
    currency char(3) NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (payment_id, entry_type),
    CHECK ((entry_type = 'CHARGE' AND amount_minor > 0)
        OR (entry_type = 'VOID' AND amount_minor < 0))
);

CREATE FUNCTION reject_ledger_mutation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'ledger_entries is append-only' USING ERRCODE = '55000';
END;
$$;

CREATE TRIGGER ledger_entries_append_only
BEFORE UPDATE OR DELETE OR TRUNCATE ON ledger_entries
FOR EACH STATEMENT EXECUTE FUNCTION reject_ledger_mutation();
