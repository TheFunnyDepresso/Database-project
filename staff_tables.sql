BEGIN TRANSACTION;

CREATE TABLE staff_members (
    id_staff_member bigint generated always as identity,
    name varchar(255),
    email varchar(255),
    contact_data varchar(255),
    bank_account_number varchar(255),
    payroll_info text,
    employed_from date,
    employed_until date,
    password_hash varchar(255),
    PRIMARY KEY (id_staff_member)
);

CREATE TABLE staff_building_assignments (
    id_staff_member bigint,
    id_building bigint,
    PRIMARY KEY (id_staff_member, id_building),
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member)
);

CREATE TABLE block_records (
    id_staff_member bigint,
    action varchar(10),
    occurred_at timestamp,
    cause varchar(255),
    PRIMARY KEY (id_staff_member, occurred_at)
);

CREATE TABLE staff_payments (
    id_staff_member bigint,
    amount numeric,
    currency character(3),
    paid_on date,
    account_number varchar(255),
    PRIMARY KEY (id_staff_member, paid_on)
);

CREATE TABLE staff_roles (
    id_staff_role bigint generated always as identity,
    name varchar(255),
    PRIMARY KEY (id_staff_role)
);

CREATE TABLE staff_role_assignments (
    id_staff_member bigint,
    id_staff_role bigint,
    starts_on date,
    ends_on date,
    PRIMARY KEY (id_staff_role, id_staff_member)
);

COMMIT;
