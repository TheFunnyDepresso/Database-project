CREATE TYPE account_status AS ENUM (
    'unverifies',
    'active',
    'blocked'
);

CREATE TABLE user_accounts(
    id_user_account bigint generated always as identity,
    username varchar(50),
    full_name varchar(150),
    email varchar(255),
    phone_number varchar(20),
    password_hash varchar(255),
    PRIMARY KEY (id_user_account)
);

CREATE TABLE companies (
    id_company bigint generated always as identity,
    name varchar(150),
    billing_data text,
    status varchar(10),
    PRIMARY KEY (id_company)
);

CREATE TABLE memberships(
    id_user_account bigint,
    id_company bigint,
    role varchar(50),
    joined_on date,
    removed_on date,
    PRIMARY KEY (id_user_account, role)
);

CREATE TABLE membership_roles(
    id_membership_role bigint generated always as identity,
    role varchar(50),
    effective_on date,
    PRIMARY KEY (id_membership_role)
);

CREATE TABLE change_history_entries(
    id_change_history_entry bigint generated always as identity,
    id_user_account bigint,
    changed_at timestamp,
    changed_table varchar(50),
    old_value text,
    new_value text,
    PRIMARY KEY (id_change_history_entry)
);

CREATE TABLE block_notices(
    id_user_account bigint,
    reason varchar(255),
    sent_on date,
    block_date date
);

CREATE TABLE invitations(
    id_user_account bigint,
    invited_email varchar(255)
);

CREATE TABLE one_time_codes();

CREATE TABLE user_groups();

CREATE TABLE group_memberships();

CREATE TABLE ownership_transfers();