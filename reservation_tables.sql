BEGIN TRANSACTION;

CREATE TYPE single_reservation_status AS ENUM (
    'confirmed',
    'cancelled',
    'completed'
);

CREATE TABLE single_reservations (
    id_single_reservation bigint generated always as identity,
    starts_at timestamp,
    ends_at timestamp,
    token_cost integer,
    allowance_part integer,
    bought_part integer,
    status varchar(10),
    cancelled_at timestamp,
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
    reason varchar(255),
    PRIMARY KEY (id_periodic_reservation, excluded_on)
);

CREATE TABLE reservation_requests (
    id_reservation_request bigint generated always as identity,
    starts_at timestamp,
    ends_at timestamp,
    PRIMARY KEY (id_reservation_request)
);

COMMIT;


