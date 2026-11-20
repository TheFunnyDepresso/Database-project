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
    status request_status not null,
    decided_at timestamp,
    response_message text,
    PRIMARY KEY (id_request)
);

CREATE TABLE accesses_grant(
    id_accesses_grant bigint generated always as identity,
    starts_at timestamp not null ,
    ends_at timestamp not null ,
    revoked_at timestamp,
    PRIMARY KEY (id_accesses_grant)
);

CREATE TABLE access_tokens(
    id_access_token bigint generated always as identity,
    token_hash varchar(255) not null unique,
    issued_at timestamp not null,
    expires_at timestamp not null,
    PRIMARY KEY (id_access_token)
);

CREATE TABLE entry_logs(
    id_entry_log bigint generated always as identity,
    id_access_token bigint not null,
    occurred_at timestamp not null,
    direction entry_direction not null,
    PRIMARY KEY (id_entry_log),
    FOREIGN KEY (id_access_token) REFERENCES access_tokens(id_access_token)
);

CREATE TABLE access_requests(
    id_access_requests bigint generated always as identity,
    id_request bigint not null,
    starts_at timestamp not null ,
    ends_at timestamp not null ,
    PRIMARY KEY (id_access_requests),
    FOREIGN KEY (id_request) REFERENCES requests(id_request)
);

COMMIT;