BEGIN TRANSACTION;

CREATE TABLE outlines (
    id_outline bigint generated always as identity,
    url text not null unique check (btrim(url) <> ''),
    PRIMARY KEY (id_outline)
);

CREATE TABLE buildings (
    id_building bigint generated always as identity,
    name varchar(100) not null unique check (btrim(name) <> ''),
    address varchar(255) not null unique check (btrim(address) <> ''),
    time_zone varchar(64) not null check (btrim(time_zone) <> ''),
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
    CONSTRAINT chk_floor_center CHECK ((center_x IS NULL) = (center_y IS NULL)),
    FOREIGN KEY(id_building) REFERENCES buildings(id_building) ON DELETE RESTRICT,
    FOREIGN KEY (id_outline) REFERENCES outlines(id_outline) ON DELETE RESTRICT
);

CREATE TABLE rooms (
    id_room bigint generated always as identity,
    id_floor bigint not null,
    room_number varchar(20) not null check (btrim(room_number) <> ''),
    id_outline bigint,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_room),
    UNIQUE (id_floor, room_number),
    CONSTRAINT chk_room_center CHECK ((center_x IS NULL) = (center_y IS NULL)),
    FOREIGN KEY (id_floor) REFERENCES floors(id_floor) ON DELETE RESTRICT,
    FOREIGN KEY (id_outline) REFERENCES outlines(id_outline) ON DELETE RESTRICT
);

CREATE TABLE space_types (
    id_space_type bigint generated always as identity ,
    name character varying(100) not null unique check (btrim(name) <> ''),
    description text,
    retired_on date,
    PRIMARY KEY (id_space_type)
);

CREATE TABLE spaces (
    id_space bigint generated always as identity,
    id_room bigint not null,
    id_space_type bigint not null ,
    name varchar(100) not null check (btrim(name) <> ''),
    capacity integer not null check (capacity > 0),
    description text,
    center_x numeric(10,3),
    center_y numeric(10,3),
    retired_on date,
    PRIMARY KEY (id_space),
    UNIQUE (id_room, name),
    CONSTRAINT chk_space_center CHECK ((center_x IS NULL) = (center_y IS NULL)),
    FOREIGN KEY (id_room) REFERENCES rooms(id_room) ON DELETE RESTRICT,
    FOREIGN KEY (id_space_type) REFERENCES space_types(id_space_type) ON DELETE RESTRICT
);

CREATE TABLE opening_hours (
    id_opening_hour bigint generated always as identity,
    id_building bigint not null,
    weekday smallint not null check (weekday BETWEEN 1 AND 7),
    opens_at time not null check (opens_at = date_trunc('hour', opens_at)),
    closes_at time not null check (closes_at = date_trunc('hour', closes_at)),
    valid_from date not null,
    PRIMARY KEY (id_opening_hour),
    UNIQUE (id_building, weekday, valid_from),
    CONSTRAINT chk_opening_hour_order CHECK (closes_at > opens_at),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building) ON DELETE RESTRICT
);

CREATE TABLE closed_days (
    id_building bigint not null ,
    closed_on date not null ,
    reason character varying(255) not null check (btrim(reason) <> ''),
    PRIMARY KEY (id_building, closed_on),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building) ON DELETE RESTRICT
);

CREATE TABLE space_token_costs (
    id_space bigint,
    tokens_per_minute integer not null check (tokens_per_minute >= 0),
    valid_from date,
    PRIMARY KEY (id_space, valid_from),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT
);

CREATE TABLE out_of_order_periods (
    id_out_of_order_period bigint generated always as identity,
    id_space bigint not null,
    id_staff_member bigint not null,
    starts_at timestamptz not null,
    ends_at timestamptz,
    reason varchar(255),
    PRIMARY KEY (id_out_of_order_period),
    CONSTRAINT chk_out_of_order_period_order CHECK (ends_at > starts_at),
    CONSTRAINT excl_out_of_order_period_space EXCLUDE USING gist (id_space WITH =,
        tstzrange(starts_at, ends_at) WITH &&),
    FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT
);

COMMIT;