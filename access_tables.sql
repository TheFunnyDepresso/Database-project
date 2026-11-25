BEGIN;

CREATE TYPE request_status AS ENUM (
    'pending',
    'granted',
    'rejected'
);

CREATE TYPE entry_direction AS ENUM (
    'in',
    'out'
);

CREATE TABLE requests(
    id_request bigint generated always as identity not null unique,
    id_asker_user_account bigint not null,
    id_decider_user_account bigint,
    id_receiver_company bigint not null,
    status request_status not null default 'pending',
    decided_at timestamptz,
    response_message text,
    PRIMARY KEY (id_request),
    CONSTRAINT chk_request_decided CHECK ((status = 'pending') = (decided_at IS NULL)
        AND (status = 'pending') = (id_decider_user_account IS NULL) AND (status <> 'pending'
        OR response_message IS NULL))
);

CREATE TABLE access_grants(
    id_access_grant bigint generated always as identity,
    id_user_group bigint,
    id_reservation bigint not null,
    id_receiver_user_account bigint,
    id_access_request bigint unique,
    id_given_by_membership bigint,
    starts_at timestamptz not null ,
    ends_at timestamptz not null ,
    revoked_at timestamptz,
    PRIMARY KEY (id_access_grant),
    CONSTRAINT chk_access_grant_one_source CHECK (num_nonnulls(id_access_request,
        id_given_by_membership) <= 1),
    CONSTRAINT chk_access_grant_order CHECK (ends_at > starts_at),
    CONSTRAINT chk_access_grant_one_receiver CHECK (num_nonnulls(id_receiver_user_account, id_user_group) = 1)
);

CREATE TABLE access_tokens(
    id_access_token bigint generated always as identity,
    id_staff_member bigint,
    id_user_account bigint,
    token_hash varchar(255) not null unique check (btrim(token_hash) <> ''),
    issued_at timestamptz not null default now(),
    expires_at timestamptz not null,
    revoked_at timestamptz,
    PRIMARY KEY (id_access_token),
    CONSTRAINT chk_access_token_one_owner CHECK (num_nonnulls(id_staff_member, id_user_account) = 1),
    CONSTRAINT chk_access_token_order CHECK (expires_at > issued_at AND revoked_at >= issued_at)
);

CREATE TABLE entry_logs(
    id_entry_log bigint generated always as identity,
    id_access_token bigint not null,
    id_space bigint not null,
    occurred_at timestamptz not null default now(),
    direction entry_direction not null,
    PRIMARY KEY (id_entry_log),
    FOREIGN KEY (id_access_token) REFERENCES access_tokens(id_access_token) ON DELETE RESTRICT
);

CREATE TABLE access_requests(
    id_access_request bigint generated always as identity,
    id_request bigint not null unique,
    id_space bigint not null,
    id_user_account bigint,
    id_user_group bigint,
    starts_at timestamptz not null ,
    ends_at timestamptz not null ,
    PRIMARY KEY (id_access_request),
    CONSTRAINT chk_access_request_order CHECK (ends_at > starts_at),
    CONSTRAINT chk_access_request_one_receiver CHECK (num_nonnulls(id_user_account, id_user_group) = 1),
    FOREIGN KEY (id_request) REFERENCES requests(id_request) ON DELETE RESTRICT
);

COMMIT;