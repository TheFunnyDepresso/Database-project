BEGIN TRANSACTION;

CREATE TYPE block_action AS ENUM (
    'block',
    'unblock'
);

CREATE TABLE staff_members (
    id_staff_member bigint generated always as identity,
    name varchar(150) not null,
    email varchar(254) not null,
    contact_data varchar(255),
    bank_account_number bytea not null, -- encrypted with pgcrypto
    payroll_info text,
    employed_from date not null,
    employed_until date,
    password_hash varchar(255) not null,
    PRIMARY KEY (id_staff_member)
);

-- only the hash of the session token is stored
CREATE TABLE staff_sessions (
    id_staff_session bigint generated always as identity,
    id_staff_member bigint not null,
    token_hash varchar(255) not null unique,
    issued_at timestamptz not null default now(),
    expires_at timestamptz not null,
    revoked_at timestamptz,
    PRIMARY KEY (id_staff_session),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member),
    CHECK (expires_at > issued_at)
);

CREATE TABLE block_records (
    id_block_record bigint generated always as identity,
    id_staff_member bigint not null,
    action block_action not null,
    occurred_at timestamptz not null default now(),
    cause varchar(255),
    PRIMARY KEY (id_block_record)
);

CREATE TABLE staff_payments (
    id_staff_payment bigint generated always as identity,
    id_staff_member bigint not null,
    amount numeric(12,2) not null,
    paid_on date not null,
    account_number bytea not null,
    PRIMARY KEY (id_staff_payment)
);

CREATE TABLE staff_permissions (
    id_staff_permission bigint generated always as identity,
    code varchar(50) not null unique,
    description text,
    is_building_level boolean not null,
    PRIMARY KEY (id_staff_permission)
);

CREATE TABLE staff_roles (
    id_staff_role bigint generated always as identity,
    name varchar(50) not null unique,
    id_inherits_from_staff_role bigint,
    has_all_permissions boolean not null default false,
    PRIMARY KEY (id_staff_role),
    FOREIGN KEY (id_inherits_from_staff_role) REFERENCES staff_roles(id_staff_role)
);

CREATE TABLE staff_role_permissions (
    id_staff_role bigint not null,
    id_staff_permission bigint not null,
    PRIMARY KEY (id_staff_role, id_staff_permission),
    FOREIGN KEY (id_staff_role) REFERENCES staff_roles(id_staff_role),
    FOREIGN KEY (id_staff_permission) REFERENCES staff_permissions(id_staff_permission)
);

CREATE TABLE staff_role_assignments (
    id_staff_role_assignment bigint generated always as identity,
    id_staff_member bigint not null,
    id_staff_role bigint not null,
    id_building bigint,
    starts_on date not null,
    ends_on date,
    PRIMARY KEY (id_staff_role_assignment),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
);

CREATE UNIQUE INDEX uq_staff_member_email ON staff_members (lower(btrim(email)));

COMMIT;
