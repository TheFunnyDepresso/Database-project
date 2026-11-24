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
    token_balance integer not null default 0 check (token_balance >= 0),
    PRIMARY KEY (id_client)
);

CREATE TABLE user_accounts(
    id_user_account bigint generated always as identity,
    id_client bigint not null unique,
    username varchar(50) not null unique check (btrim(username) <> ''),
    full_name varchar(150) not null check (btrim(full_name) <> ''),
    email varchar(254) not null check (btrim(email) ~ '^[^[:space:]@]+@[^[:space:]@]+$'),
    phone_number varchar(20) not null check (phone_number ~ '^\+?[0-9][0-9 ]*$'),
    password_hash varchar(255) not null check (btrim(password_hash) <> ''),
    status account_status not null default 'unverified',
    created_at timestamptz not null default now(),
    PRIMARY KEY (id_user_account),
    FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT
);

CREATE TABLE user_sessions(
    id_user_session bigint generated always as identity,
    id_user_account bigint not null,
    token_hash varchar(255) not null unique check (btrim(token_hash) <> ''),
    issued_at timestamptz not null,
    expires_at timestamptz not null,
    revoked_at timestamptz,
    PRIMARY KEY (id_user_session),
    CONSTRAINT chk_user_session_order CHECK (expires_at > issued_at AND revoked_at >= issued_at),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE companies (
    id_company bigint generated always as identity,
    id_client bigint not null unique,
    name varchar(150) not null unique check (btrim(name) <> ''),
    billing_data text not null check (btrim(billing_data) <> ''),
    status company_status not null default 'active',
    PRIMARY KEY (id_company),
    FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT
);

CREATE TABLE company_permissions(
    id_company_permission bigint generated always as identity,
    code varchar(50) not null unique check (btrim(code) <> ''),
    description text,
    PRIMARY KEY (id_company_permission)
);

CREATE TABLE company_roles(
    id_company_role bigint generated always as identity,
    name varchar(50) not null unique check (btrim(name) <> ''),
    id_inherits_from_company_role bigint,
    PRIMARY KEY (id_company_role),
    FOREIGN KEY (id_inherits_from_company_role) REFERENCES company_roles(id_company_role) ON DELETE RESTRICT
);

CREATE TABLE company_role_permissions(
    id_company_role bigint not null,
    id_company_permission bigint not null,
    PRIMARY KEY (id_company_role, id_company_permission),
    FOREIGN KEY (id_company_role) REFERENCES company_roles(id_company_role) ON DELETE RESTRICT,
    FOREIGN KEY (id_company_permission) REFERENCES company_permissions(id_company_permission) ON DELETE RESTRICT
);

CREATE TABLE memberships(
    id_membership bigint generated always as identity,
    id_user_account bigint not null,
    id_company bigint not null,
    id_removed_by_user_account bigint,
    joined_on date not null,
    removed_on date,
    PRIMARY KEY (id_membership),
    CONSTRAINT chk_membership_order CHECK (removed_on >= joined_on),
    CONSTRAINT chk_membership_removed_by CHECK (removed_on IS NOT NULL OR id_removed_by_user_account IS NULL),
    CONSTRAINT excl_membership_period EXCLUDE USING gist (id_user_account WITH =, id_company WITH =, daterange(joined_on, removed_on, '[)') WITH &&),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT,
    FOREIGN KEY (id_company) REFERENCES companies(id_company) ON DELETE RESTRICT,
    FOREIGN KEY (id_removed_by_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE membership_roles(
    id_membership_role bigint generated always as identity,
    id_membership bigint not null,
    id_made_by_user_account bigint,
    id_made_by_staff_member bigint,
    id_company_role bigint not null,
    effective_at timestamptz not null default now(),
    PRIMARY KEY (id_membership_role),
    UNIQUE (id_membership, effective_at),
    CONSTRAINT chk_membership_role_made_by_one CHECK (num_nonnulls(id_made_by_user_account, id_made_by_staff_member) = 1),
    FOREIGN KEY (id_membership) REFERENCES memberships(id_membership) ON DELETE RESTRICT,
    FOREIGN KEY (id_company_role) REFERENCES company_roles(id_company_role) ON DELETE RESTRICT,
    FOREIGN KEY (id_made_by_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE user_groups(
    id_user_group bigint generated always as identity,
    id_company bigint not null,
    id_created_by_user_account bigint not null,
    name varchar(100) not null check (btrim(name) <> ''),
    created_on date not null,
    PRIMARY KEY (id_user_group),
    UNIQUE (id_company, name),
    FOREIGN KEY (id_company) REFERENCES companies(id_company) ON DELETE RESTRICT,
    FOREIGN KEY (id_created_by_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE group_memberships(
    id_group_membership bigint generated always as identity,
    id_user_group bigint not null,
    id_user_account bigint not null,
    starts_on date not null default current_date,
    ends_on date,
    PRIMARY KEY (id_group_membership),
    CONSTRAINT chk_group_membership_order CHECK (ends_on >= starts_on),
    CONSTRAINT excl_group_membership_period EXCLUDE USING gist (id_user_group WITH =,
        id_user_account WITH =, daterange(starts_on, ends_on, '[)') WITH &&),
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group) ON DELETE RESTRICT,
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE change_history_entries(
    id_change_history_entry bigint generated always as identity,
    id_user_account bigint,
    id_staff_member bigint,
    changed_at timestamptz not null default now(),
    changed_table varchar(50) not null check (btrim(changed_table) <> ''),
    changed_record_key jsonb not null,
    old_value text,
    new_value text,
    PRIMARY KEY (id_change_history_entry),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE block_notices(
    id_block_notice bigint generated always as identity,
    id_user_account bigint not null,
    id_staff_member bigint not null,
    reason varchar(255) not null check (btrim(reason) <> ''),
    sent_on date not null,
    block_date date not null,
    PRIMARY KEY (id_block_notice),
    CONSTRAINT chk_block_notice_order CHECK (sent_on <= block_date),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE invitations(
    id_invitation bigint generated always as identity,
    id_company bigint not null,
    id_sender_user_account bigint not null,
    id_recipient_user_account bigint,
    invited_email varchar(254) not null check (btrim(invited_email) ~ '^[^[:space:]@]+@[^[:space:]@]+$'),
    id_company_role bigint not null,
    status invitation_status not null default 'pending',
    sent_at timestamptz not null default now(),
    answered_at timestamptz,
    PRIMARY KEY (id_invitation),
    CONSTRAINT chk_invitation_order CHECK (answered_at >= sent_at),
    CONSTRAINT chk_invitation_answered CHECK ((status = 'pending') = (answered_at IS NULL)),
    CONSTRAINT chk_invitation_recipient CHECK (status <> 'accepted' OR id_recipient_user_account IS NOT NULL),
    FOREIGN KEY (id_company) REFERENCES companies(id_company) ON DELETE RESTRICT,
    FOREIGN KEY (id_company_role) REFERENCES company_roles(id_company_role) ON DELETE RESTRICT,
    FOREIGN KEY (id_sender_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT,
    FOREIGN KEY (id_recipient_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE TABLE one_time_codes(
    id_one_time_code bigint generated always as identity,
    id_user_account bigint not null,
    purpose one_time_code_purpose not null,
    code_hash varchar(255) not null check (btrim(code_hash) <> ''),
    sent_at timestamptz not null default now(),
    expires_at timestamptz not null,
    used_at timestamptz,
    PRIMARY KEY (id_one_time_code),
    CONSTRAINT chk_one_time_code_order CHECK (expires_at > sent_at AND used_at >= sent_at AND used_at <= expires_at),
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX uq_user_account_email ON user_accounts (lower(btrim(email)));
CREATE UNIQUE INDEX uq_invitation_pending ON invitations (id_company, lower(btrim(invited_email))) WHERE status = 'pending';

COMMIT;
