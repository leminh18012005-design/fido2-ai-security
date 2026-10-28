-- Add password/Google identity and personal profile storage without changing
-- or backfilling existing users, passkeys, attempts, or sessions.
-- Apply explicitly after reviewing/backup; this project does not auto-migrate.
BEGIN;

ALTER TYPE auth_method ADD VALUE IF NOT EXISTS 'password';
ALTER TYPE auth_method ADD VALUE IF NOT EXISTS 'google';

CREATE TABLE IF NOT EXISTS user_account_extensions (
    user_id UUID PRIMARY KEY,
    password_hash TEXT,
    google_sub VARCHAR(255),
    google_picture_url TEXT,
    avatar_key VARCHAR(64),
    birth_date DATE,
    gender VARCHAR(32),
    country VARCHAR(100),
    city VARCHAR(100),
    bio VARCHAR(500),
    contact_email VARCHAR(255),
    phone VARCHAR(32),
    phone_verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_user_account_extensions_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT uq_user_account_extensions_google_sub UNIQUE (google_sub),
    CONSTRAINT ck_user_account_extensions_birth_date
        CHECK (birth_date IS NULL OR birth_date <= CURRENT_DATE)
);

COMMIT;
