#!/bin/bash
export PGHOST=localhost PGPORT=5432 PGDATABASE=coworking
psql -U postgres -v ON_ERROR_STOP=1 -f 00_rebuild.sql
for f in settings_tables building_tables client_tables staff_tables payment_tables \
        reservation_tables access_tables setting_foreign_keys functions triggers \
        procedures_accounts procedures_companies procedures_billing procedures_bookings \
        procedures_admin read_functions jobs indexes grants; do
    PGOPTIONS='-c role=coworking_owner' psql -U coworking_migrator -v ON_ERROR_STOP=1 -f "$f.sql" || break
done
psql -U postgres -v ON_ERROR_STOP=1 -f jobs_schedule.sql