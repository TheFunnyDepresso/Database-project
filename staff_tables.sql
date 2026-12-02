BEGIN TRANSACTION;

CREATE TYPE block_action AS ENUM (
    'block',
    'unblock'
);

CREATE TABLE staff_members (
    id_staff_member bigint generated always as identity,
    name varchar(150) not null check (btrim(name) <> ''),
    email varchar(254) not null check (btrim(email) ~ '^[^[:space:]@]+@[^[:space:]@]+$'),
    contact_data varchar(255),
    bank_account_number bytea not null,
    payroll_info text,
    employed_from date not null,
    employed_until date,
    password_hash varchar(255) not null check (btrim(password_hash) <> ''),
    PRIMARY KEY (id_staff_member),
    CONSTRAINT chk_staff_member_order CHECK (employed_until >= employed_from)
);

CREATE TABLE staff_sessions (
    id_staff_session bigint generated always as identity,
    id_staff_member bigint not null,
    token_hash varchar(255) not null unique check (btrim(token_hash) <> ''),
    issued_at timestamptz not null default now(),
    expires_at timestamptz not null,
    revoked_at timestamptz,
    PRIMARY KEY (id_staff_session),
    CONSTRAINT chk_staff_session_order CHECK (expires_at > issued_at AND revoked_at >= issued_at),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT
);

CREATE TABLE block_records (
    id_block_record bigint generated always as identity,
    id_staff_member bigint not null,
    id_client bigint not null,
    action block_action not null,
    occurred_at timestamptz not null default now(),
    cause varchar(255),
    PRIMARY KEY (id_block_record),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT
);

CREATE TABLE staff_payments (
    id_staff_payment bigint generated always as identity,
    id_staff_member bigint not null,
    amount numeric(12,2) not null check (amount > 0),
    id_currency character(3) not null,
    paid_on date not null,
    account_number bytea not null,
    PRIMARY KEY (id_staff_payment),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT
);

CREATE TABLE staff_permissions (
    id_staff_permission bigint generated always as identity,
    code varchar(50) not null unique check (btrim(code) <> ''),
    description text,
    is_building_level boolean not null,
    PRIMARY KEY (id_staff_permission)
);

CREATE TABLE staff_roles (
    id_staff_role bigint generated always as identity,
    name varchar(50) not null unique check (btrim(name) <> ''),
    id_inherits_from_staff_role bigint,
    PRIMARY KEY (id_staff_role),
    FOREIGN KEY (id_inherits_from_staff_role) REFERENCES staff_roles(id_staff_role) ON DELETE RESTRICT
);

CREATE TABLE staff_role_permissions (
    id_staff_role bigint not null,
    id_staff_permission bigint not null,
    PRIMARY KEY (id_staff_role, id_staff_permission),
    FOREIGN KEY (id_staff_role) REFERENCES staff_roles(id_staff_role) ON DELETE RESTRICT,
    FOREIGN KEY (id_staff_permission) REFERENCES staff_permissions(id_staff_permission) ON DELETE RESTRICT
);

CREATE TABLE staff_role_assignments (
    id_staff_role_assignment bigint generated always as identity,
    id_staff_member bigint not null,
    id_staff_role bigint not null,
    id_building bigint,
    starts_at timestamptz not null default now(),
    ends_at timestamptz,
    PRIMARY KEY (id_staff_role_assignment),
    CONSTRAINT chk_staff_role_assignment_order CHECK (ends_at >= starts_at),
    CONSTRAINT excl_staff_role_assignment_period EXCLUDE USING gist (id_staff_member WITH =, id_staff_role
        WITH =, (coalesce(id_building, 0)) WITH =, tstzrange(starts_at, ends_at) WITH &&),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT,
    FOREIGN KEY (id_staff_role) REFERENCES staff_roles(id_staff_role) ON DELETE RESTRICT,
    FOREIGN KEY (id_building) REFERENCES buildings(id_building) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX uq_staff_member_email ON staff_members (lower(btrim(email)));

COMMIT;
