#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
FILES="settings_tables building_tables client_tables staff_tables payment_tables
reservation_tables access_tables setting_foreign_keys functions triggers procedures_accounts
procedures_companies procedures_billing procedures_bookings procedures_admin read_functions
jobs indexes grants"

mask() {
    sed -E -e 's/^psql:[^:]*:[0-9]+: //' \
           -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}( [0-9:.]+)?([+-][0-9:]+)?/<time>/g'
}

build() {
    PGOPTIONS='-c client_min_messages=warning' psql -X -q -U postgres -v ON_ERROR_STOP=1 \
        -f 00_rebuild.sql > /dev/null || return 1
    for f in $FILES; do
        PGOPTIONS='-c role=coworking_owner -c client_min_messages=warning' psql -X -q -U coworking_migrator \
            -v ON_ERROR_STOP=1 -f "$f.sql" > /dev/null || return 1
    done
}

record=0
if [ "${1:-}" = "--record" ]; then
    record=1
    shift
fi
tests="${*:-$(cd tests && ls t*.sql | sed 's/\.sql$//')}"
failed=0
for t in $tests; do
    build || { echo "$t: the build failed"; exit 1; }
    psql -X -U postgres -f "tests/$t.sql" > "tests/$t.out" 2>&1
    grep ERROR "tests/$t.out" | mask > "tests/$t.errors"
    if [ $record = 1 ]; then
        cp "tests/$t.errors" "tests/expected/$t.txt"
        echo "$t: recorded $(wc -l < "tests/$t.errors") refusals"
    elif diff -q "tests/$t.errors" "tests/expected/$t.txt" > /dev/null; then
        echo "$t: pass ($(wc -l < "tests/$t.errors") refusals, all expected)"
    else
        echo "$t: FAIL"
        diff "tests/expected/$t.txt" "tests/$t.errors"
        failed=1
    fi
done
exit $failed
