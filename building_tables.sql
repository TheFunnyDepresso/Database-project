BEGIN TRANSACTION;

CREATE TABLE outlines (
    id_outline bigint generated always as identity,
    url text not null unique, -- url or path, shared by floors and rooms
    PRIMARY KEY (id_outline)
);

CREATE TABLE buildings (
    id_building bigint generated always as identity,
    name varchar(100) not null unique ,
    address varchar(255) not null unique ,
    time_zone varchar(64) not null ,
    description text,
    retired_on date,
    PRIMARY KEY (id_building)
);

CREATE TABLE floors (
    id_building bigint,
    floor_number integer,
    id_outline bigint,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_building, floor_number),
    FOREIGN KEY(id_building) REFERENCES buildings(id_building),
    FOREIGN KEY (id_outline) REFERENCES outlines(id_outline)
);

CREATE TABLE rooms (
    id_building bigint,
    floor_number integer,
    room_number varchar(20),
    id_outline bigint,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_building, floor_number, room_number),
    FOREIGN KEY (id_building, floor_number) REFERENCES floors(id_building, floor_number),
    FOREIGN KEY (id_outline) REFERENCES outlines(id_outline)
);

CREATE TABLE space_types (
    id_space_type bigint generated always as identity ,
    name character varying(100) not null unique ,
    description text,
    retired_on date,
    PRIMARY KEY (id_space_type)
);

CREATE TABLE spaces (
    id_space bigint generated always as identity,
    id_building bigint not null,
    floor_number integer not null,
    room_number varchar(20) not null,
    id_space_type bigint not null ,
    name varchar(100) not null,
    capacity integer not null,
    description text,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_space),
    UNIQUE (id_building, floor_number, room_number, name),
    FOREIGN KEY (id_building, floor_number, room_number) REFERENCES rooms(id_building, floor_number, room_number),
    FOREIGN KEY (id_space_type) REFERENCES space_types(id_space_type)
);


CREATE TABLE opening_hours (
    id_opening_hour bigint generated always as identity,
    id_building bigint not null,
    weekday smallint not null ,
    opens_at time not null ,
    closes_at time not null ,
    valid_from date not null,
    PRIMARY KEY (id_opening_hour),
    UNIQUE (id_building, weekday, valid_from),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
);

CREATE TABLE closed_days (
    id_closed_day bigint generated always as identity,
    id_building bigint not null ,
    closed_on date not null ,
    reason character varying(255) not null,
    PRIMARY KEY (id_closed_day),
    UNIQUE (id_building, closed_on),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
);

CREATE TABLE space_token_costs (
    id_space bigint,
    tokens_per_minute integer not null,
    valid_from date,
    PRIMARY KEY (id_space, valid_from),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space)
);

CREATE TABLE out_of_order_periods (
    id_space bigint,
    starts_at timestamptz,
    ends_at timestamptz,
    reason varchar(255),
    PRIMARY KEY (id_space, starts_at),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space)
);

COMMIT;