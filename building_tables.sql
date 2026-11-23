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
    id_floor bigint generated always as identity,
    id_building bigint not null,
    floor_number integer not null,
    id_outline bigint,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_floor),
    UNIQUE (id_building, floor_number),
    FOREIGN KEY(id_building) REFERENCES buildings(id_building),
    FOREIGN KEY (id_outline) REFERENCES outlines(id_outline)
);

CREATE TABLE rooms (
    id_room bigint generated always as identity,
    id_floor bigint not null,
    room_number varchar(20) not null,
    id_outline bigint,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_room),
    UNIQUE (id_floor, room_number),
    FOREIGN KEY (id_floor) REFERENCES floors(id_floor),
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
    id_room bigint not null,
    id_space_type bigint not null ,
    name varchar(100) not null,
    capacity integer not null,
    description text,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_space),
    UNIQUE (id_room, name),
    FOREIGN KEY (id_room) REFERENCES rooms(id_room),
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
    id_building bigint not null ,
    closed_on date not null ,
    reason character varying(255) not null,
    PRIMARY KEY (id_building, closed_on),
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
    id_out_of_order_period bigint generated always as identity,
    id_space bigint not null,
    starts_at timestamptz not null,
    ends_at timestamptz not null,
    reason varchar(255),
    PRIMARY KEY (id_out_of_order_period),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space)
);

COMMIT;