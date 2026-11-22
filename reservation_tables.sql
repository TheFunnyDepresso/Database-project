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

CREATE TABLE single_reservations (
    id_single_reservation bigint generated always as identity,
    starts_at timestamptz,
    ends_at timestamptz,
    token_cost integer,
    allowance_part integer,
    bought_part integer,
    status single_reservation_status,
    cancelled_at timestamptz,
    cancel_reason varchar(255),
    cancelled_by_kind varchar(10),
    repeat_date date,
    PRIMARY KEY (id_single_reservation)
);

CREATE TABLE periodic_reservations (
    id_periodic_reservation bigint generated always as identity,
    start_time time,
    end_time time,
    starts_on date,
    ends_on date,
    weekday smallint,
    PRIMARY KEY (id_periodic_reservation)
);

CREATE TABLE excluded_dates (
    id_periodic_reservation bigint,
    excluded_on date,
    reason varchar(30),
    PRIMARY KEY (id_periodic_reservation, excluded_on)
);

CREATE TABLE reservation_requests (
    id_reservation_request bigint generated always as identity,
    starts_at timestamptz,
    ends_at timestamptz,
    PRIMARY KEY (id_reservation_request)
);

COMMIT;


