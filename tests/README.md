# Tests

Each test file builds its own data on a fresh database and checks that the database accepts what it should and refuses what it should. A refused statement prints an `ERROR` line with the rule name. `expected/` holds the error lines each test must give, in order, with dates and times replaced by `<time>`.

Warning: the runner rebuilds the database before every test, so run it only on a test database.

## Run all tests

From Git Bash, Linux or macOS, in the repository folder:

```bash
export PGHOST=localhost PGPORT=5432 PGDATABASE=coworking_test
bash tests/run_tests.sh
```

Run some tests only:

```bash
bash tests/run_tests.sh t20 t26
```

Each test prints `pass` with its number of refusals, or `FAIL` with the difference to `expected/`. The script ends with exit code 1 when a test fails. The output of each run is kept in `tests/<test>.out` and `tests/<test>.errors`, which git ignores.

The runner needs:

- `psql` on the path;
- the roles from `00_rebuild.sql` (the first build creates them);
- `postgres` as superuser, because the tests insert reference data directly and some move dates back with `session_replication_role`.
- the passwords of `postgres`, `coworking_migrator` and `coworking_backend` in a password file: the runner builds as postgres and coworking_migrator before every test, and t27 also logs in as coworking_backend with `\c`. The main README (Passwords for the build) shows the file; use your test database's name in it, for example `localhost:5432:coworking_test:coworking_backend:<password>`.

After a change that is meant to change the results, check the new output and record it as expected:

```bash
bash tests/run_tests.sh --record t26
```

## Run one test by hand

Build the database as in the main README, then run the test as `postgres`:

```bash
psql -U postgres -f tests/t26.sql > t26.out 2>&1
grep ERROR t26.out
```

In DataGrip, run the file on the `postgres` data source. The `\gset`, `\set` and `\echo` lines are psql commands, so run the tests with psql.

## What each test covers

| Test | Covers |
| --- | --- |
| t14 | Triggers of step 14: periods, payments, booking paths, booking checks, cancellations, status moves |
| t16 | Rules from the requirements review: token entries, token costs, frozen subscriptions, retired places, code and token lifetimes, group and invitation rules |
| t17 | Settings, subscription period length, sessions, permissions, prices, the cost split, free spaces and door checks |
| t18 | Dated values: valid values never change, planned ones can be changed or removed |
| t19 | Account procedures: register, verify, log in, password reset, staff log in |
| t20 | Companies, billing, requests, bookings, periodic reservations, staff actions, doors, tier changes |
| t21 | Places, closures with full return, prices, staff, blocking, settings and the first reads |
| t22 | Review fixes: removed members, future end of a periodic reservation, blocking, balance reads, edit procedures, system admin permissions |
| t23 | The remaining procedures |
| t24 | The jobs, invitations of verified accounts, grandfathered subscriptions, settings and run_jobs |
| t25 | Change history of deletes and of role tables, schema_version |
| t26 | Read functions: public catalog, client reads, staff reads, grants on cancelled reservations, opening hours on a later date, hidden history columns |
| t27 | Rights: what coworking_backend can and can't do, the migrator without SET ROLE, timeouts, and the grants check stopping a wrong build |
