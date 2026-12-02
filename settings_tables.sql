BEGIN TRANSACTION;

CREATE TABLE settings (
    code varchar(50) not null check (btrim(code) <> ''),
    value interval not null check (value > interval '0'),
    description text not null check (btrim(description) <> ''),
    PRIMARY KEY (code)
);

INSERT INTO settings (code, value, description) VALUES
    ('subscription_period', '720 hours',
        'Length of one subscription period, copied to each new subscription'),
    ('repeat_grace', '14 days',
        'How long unpaid repeats wait after their periodic reservation became overdue'),
    ('access_token_lifetime', '20 minutes', 'How long an access token opens doors after it is issued'),
    ('verification_code_lifetime', '24 hours', 'How long an email verification code works'),
    ('reset_code_lifetime', '30 minutes', 'How long a password reset code works'),
    ('user_session_lifetime', '7 days', 'How long a user session lasts after its last use'),
    ('staff_session_lifetime', '8 hours', 'How long a staff session lasts after its last use'),
    ('repeat_lead_time', '28 days', 'How far ahead repeats are created and paid; longer than repeat_grace'),
    ('unverified_account_cleanup', '14 days', 'How long an unverified account is kept before it is deleted'),
    ('booking_change_deadline', '1 hour',
        'How long before its start a client can still change or cancel a booking'),
    ('payment_timeout', '3 days', 'How long a payment can stay pending before it counts as failed');

CREATE TABLE schema_versions (
    version integer not null check (version > 0),
    description text not null check (btrim(description) <> ''),
    applied_at timestamptz not null default now(),
    PRIMARY KEY (version)
);

INSERT INTO schema_versions (version, description) VALUES (1, 'First build');

COMMIT;
