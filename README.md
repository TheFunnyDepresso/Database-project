# Coworking database

A PostgreSQL 16 database for a coworking business: buildings and spaces, individual and company clients, subscriptions, tokens, single and weekly reservations, access grants, door entries, staff, invoices and scheduled jobs. All business rules live in the database (constraints, triggers and procedures). The backend only calls the procedures and read functions documented in [docs/](docs/README.md). Every function and procedure has a short comment above it saying what it does, and [docs/design.md](docs/design.md) explains why each group exists.

Status: implementation steps 1 to 19 are done. Still to come: step 20 (seed data), step 21 (data dictionary) and step 22 (sample data and performance checks).

## What you need

- PostgreSQL 16 or later with the contrib extensions `btree_gist` and `pgcrypto` (they ship with every normal PostgreSQL install).
- A superuser (normally `postgres`) for `00_rebuild.sql` and `jobs_schedule.sql`.
- For scheduled jobs: the `pg_cron` extension on a Linux or Docker server (pg_cron doesn't run on Windows). Without it the database still works, and the backend runs the jobs itself (see Scheduled jobs).

## Roles

`00_rebuild.sql` creates three roles if they don't exist yet:

| Role | Login | Used for |
| --- | --- | --- |
| coworking_owner | no | Owns every table, function and procedure |
| coworking_migrator | yes | Runs the build scripts, acting as coworking_owner |
| coworking_backend | yes | The application: runs the procedures and read functions, nothing else |

Give the two login roles passwords once, after the first build, by connecting as `postgres` with psql:

```
\password coworking_migrator
\password coworking_backend
```

psql asks for each password and sends only its hash, so no password is ever written in a file, the shell history or the server log. Passwords are never kept in this repository.

What each role can do (set by `00_rebuild.sql` and `grants.sql`):

- coworking_owner owns every object and can't log in. None of the three roles is a superuser or can create databases, roles or replication connections, or bypass row security.
- coworking_migrator can do nothing by itself: it doesn't inherit the owner's rights, so every script must run with `SET ROLE coworking_owner` (or `PGOPTIONS='-c role=coworking_owner'`). A script run without it fails at its first statement.
- coworking_backend can run every procedure and read function (the SECURITY DEFINER routines documented in [docs/](docs/README.md)) and nothing else: no rights on any table, sequence, helper function or pgcrypto function, no CREATE and no temporary tables. It has at most 50 connections, `statement_timeout = 30s` and `idle_in_transaction_session_timeout = 60s`.
- Only coworking_backend, coworking_migrator and superusers can connect to the database; PUBLIC can't connect or make temporary tables. Any other login you use on this database needs `GRANT CONNECT` from a superuser.

`grants.sql` ends with a check that stops the build if anything here is off, for example an object not owned by coworking_owner or a right the backend shouldn't have.

The database and both login roles run in UTC.

## Build the database from scratch

Warning: `00_rebuild.sql` drops the whole `public` schema, with all its data, and builds it again.

Run the files in this order. Each file runs in its own transaction, so stop at the first error:

| Step | File | Run as |
| --- | --- | --- |
| 1 | 00_rebuild.sql | postgres (superuser) |
| 2 | settings_tables.sql | coworking_migrator with role coworking_owner |
| 3 | building_tables.sql | coworking_migrator with role coworking_owner |
| 4 | client_tables.sql | coworking_migrator with role coworking_owner |
| 5 | staff_tables.sql | coworking_migrator with role coworking_owner |
| 6 | payment_tables.sql | coworking_migrator with role coworking_owner |
| 7 | reservation_tables.sql | coworking_migrator with role coworking_owner |
| 8 | access_tables.sql | coworking_migrator with role coworking_owner |
| 9 | setting_foreign_keys.sql | coworking_migrator with role coworking_owner |
| 10 | functions.sql | coworking_migrator with role coworking_owner |
| 11 | triggers.sql | coworking_migrator with role coworking_owner |
| 12 | procedures_accounts.sql | coworking_migrator with role coworking_owner |
| 13 | procedures_companies.sql | coworking_migrator with role coworking_owner |
| 14 | procedures_billing.sql | coworking_migrator with role coworking_owner |
| 15 | procedures_bookings.sql | coworking_migrator with role coworking_owner |
| 16 | procedures_admin.sql | coworking_migrator with role coworking_owner |
| 17 | read_functions.sql | coworking_migrator with role coworking_owner |
| 18 | jobs.sql | coworking_migrator with role coworking_owner |
| 19 | indexes.sql | coworking_migrator with role coworking_owner |
| 20 | grants.sql | coworking_migrator with role coworking_owner |
| 21 | jobs_schedule.sql | postgres, in the pg_cron database (optional) |

"With role coworking_owner" means the session runs `SET ROLE coworking_owner;` first, so the objects belong to the owner role.

### Passwords for the build

The build logs in as `postgres` once and as `coworking_migrator` for every other file, so put both passwords in a password file and psql won't ask each time. On Windows the file is `%APPDATA%\postgresql\pgpass.conf`, elsewhere `~/.pgpass` (only you may read it: `chmod 600 ~/.pgpass`). One line per login, `host:port:database:user:password`:

```
localhost:5432:coworking:postgres:<postgres password>
localhost:5432:coworking:coworking_migrator:<migrator password>
localhost:5432:coworking:coworking_backend:<backend password>
```

The very first build runs before the migrator has a password: run `00_rebuild.sql` as postgres, set the passwords with `\password` (see Roles), then run the rest.

### With psql (Linux, macOS, Git Bash)

```bash
export PGHOST=localhost PGPORT=5432 PGDATABASE=coworking
psql -U postgres -v ON_ERROR_STOP=1 -f 00_rebuild.sql
for f in settings_tables building_tables client_tables staff_tables payment_tables \
         reservation_tables access_tables setting_foreign_keys functions triggers \
         procedures_accounts procedures_companies procedures_billing procedures_bookings \
         procedures_admin read_functions jobs indexes grants; do
  PGOPTIONS='-c role=coworking_owner' psql -U coworking_migrator -v ON_ERROR_STOP=1 -f "$f.sql" || break
done
psql -U postgres -v ON_ERROR_STOP=1 -f jobs_schedule.sql
```

### With psql in PowerShell

```powershell
$env:PGHOST = "localhost"; $env:PGPORT = "5432"; $env:PGDATABASE = "coworking"
psql -U postgres -v ON_ERROR_STOP=1 -f 00_rebuild.sql
$files = "settings_tables","building_tables","client_tables","staff_tables","payment_tables",
         "reservation_tables","access_tables","setting_foreign_keys","functions","triggers",
         "procedures_accounts","procedures_companies","procedures_billing","procedures_bookings",
         "procedures_admin","read_functions","jobs","indexes","grants"
$env:PGOPTIONS = "-c role=coworking_owner"
foreach ($f in $files) { psql -U coworking_migrator -v ON_ERROR_STOP=1 -f "$f.sql"; if ($LASTEXITCODE -ne 0) { break } }
Remove-Item Env:PGOPTIONS
```

### With DataGrip

1. Make two data sources for the same database: one as `postgres`, one as `coworking_migrator`. On the migrator source, open Options and set the startup script to `SET ROLE coworking_owner;`.
2. Run `00_rebuild.sql` on the `postgres` source.
3. Run steps 2 to 20 from the table above, one file at a time and in that order, on the migrator source (right-click the file, then Run).
4. Optionally run `jobs_schedule.sql` on the `postgres` source.

### Check the build

```sql
SELECT count(*) FROM pg_tables WHERE schemaname = 'public';   -- 56
SELECT schema_version();   -- 1
CALL run_jobs();   -- billed 0, failed 0, expired 0, repeats 0, ended 0, completed 0, deleted 0
```

## First data

The seed data (roles, permissions, PLN, tiers, the first system admin) comes with step 20. Until then, a first system admin can be created by hand as `coworking_migrator` with role `coworking_owner`. Admin, role and assignment go in one transaction, because the database always needs a system admin:

```sql
BEGIN;
INSERT INTO staff_roles (name) VALUES ('system admin');
INSERT INTO staff_permissions (code, is_building_level) VALUES
    ('staff.manage', false), ('staff_role.manage', false), ('company_role.manage', false),
    ('settings.manage', false), ('building.create', false), ('building.manage', true), ('building.manage_any', false);
INSERT INTO staff_members (name, email, bank_account_number, employed_from, password_hash)
VALUES ('Admin', 'admin@example.com', '\x00', current_date, crypt('change-me-now', gen_salt('bf')));
INSERT INTO staff_role_assignments (id_staff_member, id_staff_role, starts_at)
SELECT m.id_staff_member, r.id_staff_role, now() FROM staff_members m, staff_roles r
WHERE m.email = 'admin@example.com' AND r.name = 'system admin';
COMMIT;
CALL staff_log_in('admin@example.com', 'change-me-now', NULL);
```

The system admin role gets every staff permission automatically, also the ones added later. From there, everything else is done through the procedures in [docs/admin.md](docs/admin.md). The full list of permission codes and default roles is in [docs/permissions.md](docs/permissions.md).

## Tests

`tests/` holds the test files with the error lines each one must give. `bash tests/run_tests.sh` rebuilds the database before every test and compares the results; run it only on a test database. [tests/README.md](tests/README.md) explains how to run them and what each one covers.

## Scheduled jobs

`jobs.sql` holds seven jobs and `run_jobs()`, which runs them all in order ([docs/jobs.md](docs/jobs.md)). They need no session token and are safe to run again.

### With pg_cron (Linux or Docker)

1. Install pg_cron. On Debian or Ubuntu with the PostgreSQL apt repository: `apt-get install postgresql-16-cron`.
2. In `postgresql.conf`, set:

   ```
   shared_preload_libraries = 'pg_cron'
   cron.database_name = 'coworking'
   ```

   `cron.database_name` must be the project database. Then restart PostgreSQL.
3. Run `jobs_schedule.sql` as `postgres` in that database. It creates the extension and schedules the jobs. If pg_cron isn't installed, it only prints a notice.

The schedule:

| Job | Runs |
| --- | --- |
| bill_due_periods | every 15 minutes |
| fail_stale_payments | every hour |
| expire_unpaid_repeats | every 15 minutes |
| create_due_repeats | every 15 minutes |
| complete_past_reservations | every 15 minutes |
| end_finished_periodics | daily at 00:05 UTC |
| delete_unverified_accounts | daily at 03:30 UTC |

To check on the jobs:

```sql
SELECT jobname, schedule, command FROM cron.job;
SELECT jobid, status, return_message, start_time FROM cron.job_run_details ORDER BY start_time DESC LIMIT 20;
```

A rebuild with `00_rebuild.sql` doesn't remove the schedules (they live in the `cron` schema), and they pick up the rebuilt procedures by name. Running `jobs_schedule.sql` again updates them.

Docker example with pg_cron:

```dockerfile
FROM postgres:16
RUN apt-get update && apt-get install -y postgresql-16-cron && rm -rf /var/lib/apt/lists/*
```

```bash
docker build -t coworking-db .
docker run -d --name coworking-db -p 5432:5432 -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=coworking \
  coworking-db -c shared_preload_libraries=pg_cron -c cron.database_name=coworking
```

### Without pg_cron

The backend runs `CALL run_jobs();` every 15 minutes from trusted code. Each job handles a limited batch, so a run stays well inside the backend's 30-second statement timeout.

## Settings

Values such as session lengths, the 28-day repeat lead time, the 14-day grace period and the 3-day payment timeout are stored in the `settings` table. Change them with `set_setting` without a rebuild; [docs/README.md](docs/README.md) lists them all.

## Schema versions and migrations

`schema_versions` has one row per version of the structure: its number, a description and when it was applied. A fresh build is version 1. `schema_version()` returns the version the database is at.

A later change is a migration script in `migrations/`, named after its version, for example `002_add_x.sql`, with an undo script `002_add_x_undo.sql`. Every migration runs in one transaction and applies only when the database is at the version before it, so running it a second time changes nothing:

```sql
BEGIN;
SELECT schema_version() = 1 AS ready \gset
\if :ready
ALTER TABLE spaces ADD COLUMN note text;
INSERT INTO schema_versions (version, description) VALUES (2, 'Add spaces.note');
\endif
COMMIT;
```

The undo script does the opposite and deletes the version row, guarded the same way with `schema_version() = 2`. Run migrations as `coworking_migrator` with `SET ROLE coworking_owner`, like the build, and run `grants.sql` again after every migration: it gives the backend EXECUTE on any new procedure or read function and checks the rights again. It is safe to run any number of times.

## Operations

These requirements are met by how the server is run, not by the SQL in this repository.

| Requirement | How |
| --- | --- |
| R06 crash safety | Keep the PostgreSQL defaults `fsync = on`, `synchronous_commit = on` and `full_page_writes = on`. A committed transaction then survives a crash or restart |
| R07 daily backup, last 7 kept | Run `pg_dump -Fc coworking` every night from cron and delete dumps older than 7 days |
| R13 encrypted backups | Encrypt each dump before it leaves the server, for example `gpg --symmetric --cipher-algo AES256`, and keep the key outside the backup storage |
| R08 monthly restore test | Once a month restore the latest dump into a scratch database with `pg_restore -d coworking_restore` and compare row counts of the main tables |
| R09 restore within 4 hours, at most 24 hours lost | The daily dump limits the loss to 24 hours. Time the monthly restore test; it must finish under 4 hours |
| R10 99.5% availability | Run PostgreSQL with automatic restart (systemd or Docker `--restart unless-stopped`), monitor it, and log every outage with its start and end |
| S02 archive after 24 months | Once a month copy completed and cancelled reservations older than 24 months, with their singles, periodic reservations and payments, into an archive database (`COPY (SELECT ...) TO` and `COPY ... FROM`), where they can still be read. They also stay in the main database, because history is never deleted (F25b) |

A nightly backup on Linux:

```bash
f=/backups/coworking_$(date +%F).dump
pg_dump -Fc -d coworking -f "$f"
gpg --batch --symmetric --cipher-algo AES256 --passphrase-file /root/backup.key "$f" && rm "$f"
find /backups -name 'coworking_*.dump.gpg' -mtime +7 -delete
```

## Files

| File | Contents |
| --- | --- |
| 00_rebuild.sql | Roles, a fresh public schema, extensions, UTC |
| settings_tables.sql | settings table and its starting values, schema versions |
| building_tables.sql | buildings, floors, rooms, outlines, space types, spaces, opening hours, closed days, out-of-order periods, space token costs |
| client_tables.sql | clients, user accounts and sessions, companies, memberships and their roles, company roles and permissions, user groups, invitations, one-time codes, change history |
| staff_tables.sql | staff members and sessions, staff roles, permissions and assignments, staff payments, block records |
| payment_tables.sql | currencies, tiers, prices, allowances, payment methods, subscriptions, periods, token purchases, payments, token entries, invoices |
| reservation_tables.sql | reservations, single and periodic reservations, reservation requests |
| access_tables.sql | requests, access requests, access grants, access tokens, entry logs |
| setting_foreign_keys.sql | Foreign keys between the table files |
| functions.sql | Helper functions (settings, sessions, permissions, prices, booking and door checks, locks) |
| triggers.sql | Every trigger (business rules, status moves, change history) |
| procedures_*.sql | Procedures the backend calls, by area |
| read_functions.sql | Read functions: public catalog lists, client reads and staff reads |
| jobs.sql | Scheduled jobs and run_jobs |
| indexes.sql | Lookup indexes |
| grants.sql | Rights of the backend and the check of every role's rights |
| jobs_schedule.sql | pg_cron schedule (optional) |
| docs/ | Backend reference: every procedure, read function and job, errors, permissions, and why the functions exist (design.md) |
| tests/ | Test files, their expected errors and the runner |
