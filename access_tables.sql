BEGIN TRANSACTION;

CREATE TYPE request_status AS ENUM (
    'pending',
    'granted',
    'rejected'
);

CREATE TABLE requests(
    id_request bigint generated always as identity not null unique,
    status request_status,
    decided_at timestamp,
    response_message text,
    PRIMARY KEY (id_request)
);

CREATE TABLE accesses_grant(
    id_accesses_grant bigint generated always as identity,
    starts_at timestamp,
    ends_at timestamp,
    revoked_at timestamp,
    PRIMARY KEY (id_accesses_grant)
);

CREATE TABLE entry_logs(
    id_entry_log bigint generated always as identity,
    id_access_token bigint not null,
    occurred_at timestamp,
    PRIMARY KEY (id_entry_log),
    FOREIGN KEY (id_access_token) REFERENCES access_tokens(id_access_token)
);

CREATE TABLE access_tokens(
    id_access_token bigint generated always as identity,
    token_hash varchar(255),
    issued_at timestamp,
    expires_at timestamp,
    PRIMARY KEY (id_access_token)
);

CREATE TABLE access_requests(
    id_access_requests bigint generated always as identity,
    id_request bigint,
    starts_at timestamp,
    ends_at timestamp,
    PRIMARY KEY (id_access_requests),
    FOREIGN KEY (id_request) REFERENCES requests(id_request)
);

COMMIT;