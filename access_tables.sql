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
    PRIMARY KEY (id_request)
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
    -- created by accepting an access request, or given directly by a member; exactly one
    CONSTRAINT chk_access_grant_one_source CHECK (num_nonnulls(id_access_request, id_given_by_membership) <= 1)
);

CREATE TABLE access_tokens(
    id_access_token bigint generated always as identity,
    id_staff_member bigint,
    id_user_account bigint,
    token_hash varchar(255) not null unique,
    issued_at timestamptz not null default now(),
    expires_at timestamptz not null,
    revoked_at timestamptz,
    PRIMARY KEY (id_access_token)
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
    FOREIGN KEY (id_request) REFERENCES requests(id_request) ON DELETE RESTRICT
);

COMMIT;