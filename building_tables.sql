BEGIN TRANSACTION;

CREATE TABLE outlines (
    id_outline bigint generated always as identity,
    PRIMARY KEY (id_outline)
);

CREATE TABLE buildings (
    id_building bigint generated always as identity,
    name varchar(100),
    address varchar(100),
    time_zone varchar(64),
    description text,
    retired_on date,
    PRIMARY KEY (id_building)
);

CREATE TABLE floors (
    id_building bigint,
    floor_number bigint,
    retired_on date,
    PRIMARY KEY (id_building, floor_number),
    FOREIGN KEY(id_building) REFERENCES buildings(id_building)
);

CREATE TABLE rooms (
    id_building bigint,
    floor_number bigint,
    room_number varchar(20),
    retired_on date,
    PRIMARY KEY (id_building, floor_number, room_number),
    FOREIGN KEY (id_building, floor_number) REFERENCES floors(id_building, floor_number)
);

CREATE TABLE space_types (
    id_space_type bigint generated always as identity ,
    name character varying(100),
    description text,
    retired_on date,
    PRIMARY KEY (id_space_type)
);

CREATE TABLE spaces (
    id_space bigint generated always as identity,
    id_building bigint,
    floor_number bigint,
    room_number varchar(20),
    id_space_type bigint,
    name varchar(100),
    capacity integer,
    description text,
    retired_on date,
    PRIMARY KEY (id_space),
    FOREIGN KEY (id_building, floor_number, room_number) REFERENCES rooms(id_building, floor_number, room_number),
    FOREIGN KEY (id_space_type) REFERENCES space_types(id_space_type)
);


CREATE TABLE opening_hours (
    id_opening_hour bigint generated always as identity,
    id_building bigint,
    weekday smallint,
    opens_at time,
    closes_at time,
    valid_from date,
    PRIMARY KEY (id_opening_hour),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
);

CREATE TABLE closed_days (
    id_closed_day bigint generated always as identity,
    id_building bigint,
    closed_on date,
    reason character varying(255),
    PRIMARY KEY (id_closed_day),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
);

CREATE TABLE space_token_costs (
    id_space bigint,
    tokens_per_minute integer,
    valid_from date,
    PRIMARY KEY (id_space, valid_from),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space)
);

CREATE TABLE out_of_order_periods (
    id_space bigint,
    starts_at timestamp,
    ends_at timestamp,
    reason varchar(255),
    PRIMARY KEY (id_space, starts_at, ends_at),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space)
);

COMMIT;