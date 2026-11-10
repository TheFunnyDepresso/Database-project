CREATE TABLE buildings (
    id_building bigint generated always as identity,
    name varchar(100),
    address varchar(100),
    time_zone varchar(64),
    description text,
    retired_on date
);

CREATE TABLE floors (
    id_building integer,
    floor_number integer,
    retired_on date,
    primary key (id_building, floor_number)
);

CREATE TABLE rooms (
    id_building integer,
    floor_number integer,
    room_number varchar(20),
    retired_on date,
    primary key (id_building, floor_number, room_number)
);

CREATE TABLE spaces (
    id_space bigint generated always as identity,
    id_building integer,
    floor_number integer,
    room_number integer,
    id_space_type integer,
    name varchar(100),
    capacity integer,
    description text,
    retired_on date
);

CREATE TABLE space_types (
    id_space_type bigint generated always as identity ,
    name character varying(100),
    description text,
    retired_on date
);

CREATE TABLE opening_hours (
    id_opening_hour bigint generated always as identity,
    id_building integer,
    weekday smallint,
    opens_at time,
    closes_at time,
    valid_from date
);

CREATE TABLE closed_day (
    id_closed_day bigint generated always as identity,
    id_building integer,
    closed_on date,
    reason character varying(255)
);

CREATE TABLE outline (
    id_outline bigint generated always as identity
);

CREATE TABLE space_token_cost (
    id_space integer,
    tokens_per_minute integer,
    valid_from date
);

CREATE TABLE out_of_order_period (
    space_id integer,
    starts_at timestamp,
    ends_at timestamp,
    reason varchar(255)
);