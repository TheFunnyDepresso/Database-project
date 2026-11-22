BEGIN TRANSACTION;

CREATE TYPE account_status AS ENUM (
    'unverified',
    'active',
    'blocked'
);

CREATE TYPE company_status AS ENUM (
    'active',
    'blocked'
);

CREATE TYPE invitation_status AS ENUM (
    'pending',
    'accepted',
    'declined'
);

CREATE TYPE one_time_code_purpose AS ENUM (
    'email_verification',
    'password_reset'
);

CREATE TABLE clients(
    id_client bigint generated always as identity,
    PRIMARY KEY (id_client)
);

CREATE TABLE account_statuses (
    id_account_status bigint generated always as identity,
    id_client bigint not null,
    account_status account_status not null,
    PRIMARY KEY (id_account_status),
    FOREIGN KEY (id_client) REFERENCES clients(id_client)
);

CREATE TABLE user_accounts(
    id_user_account bigint generated always as identity,
    id_client bigint not null,
    username varchar(50) not null unique,
    full_name varchar(150) not null,
    email varchar(254) not null unique,
    phone_number varchar(20) not null,
    password_hash varchar(255) not null,
    PRIMARY KEY (id_user_account),
    FOREIGN KEY (id_client) REFERENCES clients(id_client)
);

CREATE TABLE companies (
    id_company bigint generated always as identity,
    id_client bigint not null,
    id_owner_user_account bigint not null,
    name varchar(150) not null unique,
    billing_data text not null,
    PRIMARY KEY (id_company),
    FOREIGN KEY (id_client) REFERENCES clients(id_client),
    FOREIGN KEY (id_owner_user_account) REFERENCES user_accounts(id_user_account)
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
    id_membership bigint generated always as identity,
    id_user_account bigint,
    id_company bigint,
    id_removed_by_user_account bigint,
    joined_on date,
    removed_on date,
    PRIMARY KEY (id_membership),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account),
    FOREIGN KEY (id_company) REFERENCES companies(id_company),
    FOREIGN KEY (id_removed_by_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE user_groups(
    id_user_group bigint generated always as identity,
    id_company bigint,
    id_created_by_user_account bigint,
    name varchar(100),
    created_on date,
    PRIMARY KEY (id_user_group),
    FOREIGN KEY (id_company) REFERENCES companies(id_company),
    FOREIGN KEY (id_created_by_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE group_memberships(
    id_group_membership bigint generated always as identity,
    id_user_group bigint,
    id_user_account bigint,
    starts_on date,
    ends_on date,
    PRIMARY KEY (id_group_membership),
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE change_history_entries(
    id_change_history_entry bigint generated always as identity,
    id_user_account bigint,
    changed_at timestamptz,
    changed_table varchar(50),
    changed_record_id integer,
    old_value text,
    new_value text,
    PRIMARY KEY (id_change_history_entry),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE block_notices(
    id_block_notice bigint generated always as identity,
    id_user_account bigint,
    reason varchar(255),
    sent_on date,
    block_date date,
    PRIMARY KEY (id_block_notice),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE invitations(
    id_invitation bigint generated always as identity,
    id_company bigint,
    id_sender_user_account bigint,
    id_recipient_user_account bigint,
    invited_email varchar(254),
    role varchar(50),
    status invitation_status,
    sent_at timestamptz,
    answered_at timestamptz,
    PRIMARY KEY (id_invitation),
    FOREIGN KEY (id_company) REFERENCES companies(id_company),
    FOREIGN KEY (id_sender_user_account) REFERENCES user_accounts(id_user_account),
    FOREIGN KEY (id_recipient_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE one_time_codes(
    id_one_time_code bigint generated always as identity,
    id_user_account bigint,
    purpose one_time_code_purpose,
    code_hash varchar(255),
    sent_at timestamptz,
    expires_at timestamptz,
    used_at timestamptz,
    PRIMARY KEY (id_one_time_code),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account)
);

CREATE TABLE ownership_transfers(
    id_ownership_transfer bigint generated always as identity,
    id_company bigint,
    id_from_user_account bigint,
    id_to_user_account bigint,
    transferred_on date,
    PRIMARY KEY (id_ownership_transfer),
    FOREIGN KEY (id_company) REFERENCES companies(id_company),
    FOREIGN KEY (id_from_user_account) REFERENCES user_accounts(id_user_account),
    FOREIGN KEY (id_to_user_account) REFERENCES user_accounts(id_user_account)
);

COMMIT;