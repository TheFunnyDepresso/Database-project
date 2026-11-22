BEGIN TRANSACTION;

CREATE TYPE single_reservation_status AS ENUM (
    'confirmed',
    'unpaid',
    'cancelled',
    'completed',
    'no_show'
);

CREATE TYPE periodic_reservation_status AS ENUM (
    'active',
    'payment_overdue',
    'ended'
);

-- parent of single and periodic reservations; client, space and booking path are added in setting_foreign_keys.sql
CREATE TABLE reservations (
    id_reservation bigint generated always as identity,
    created_at timestamptz not null default now(),
    PRIMARY KEY (id_reservation)
);

CREATE TABLE single_reservations (
    id_single_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    starts_at timestamptz,
    ends_at timestamptz,
    token_cost integer,
    allowance_part integer,
    bought_part integer,
    status single_reservation_status,
    cancelled_at timestamptz,
    cancel_reason varchar(255),
    repeat_date date,
    PRIMARY KEY (id_single_reservation),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation)
);

CREATE TABLE periodic_reservations (
    id_periodic_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    id_payment_method bigint,
    status periodic_reservation_status,
    start_time time,
    end_time time,
    starts_on date,
    ends_on date,
    weekday smallint,
    PRIMARY KEY (id_periodic_reservation),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation),
    FOREIGN KEY (id_payment_method) REFERENCES payment_methods(id_payment_method)
);

CREATE TABLE reservation_requests (
    id_reservation_request bigint generated always as identity,
    starts_at timestamptz,
    ends_at timestamptz,
    PRIMARY KEY (id_reservation_request)
);

COMMIT;


