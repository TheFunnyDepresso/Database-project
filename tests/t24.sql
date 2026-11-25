\set ON_ERROR_STOP 0
\set VERBOSITY terse
BEGIN;
INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('Admin','admin@x.pl','\x00','2026-01-01',crypt('adminpass1',gen_salt('bf'))),('Desk','desk@x.pl','\x00','2026-01-01',crypt('deskpass1',gen_salt('bf'))),('Mgr','mgr@x.pl','\x00','2026-01-01',crypt('mgrpass12',gen_salt('bf')));
SELECT set_config('app.id_staff_member','1',true);
INSERT INTO buildings(name,address,time_zone) VALUES ('B1','A1','Europe/Warsaw'),('B2','A2','UTC');
INSERT INTO floors(id_building,floor_number) VALUES (1,0),(2,0);
INSERT INTO rooms(id_floor,room_number) VALUES (1,'1'),(2,'1');
INSERT INTO space_types(name) VALUES ('desk');
INSERT INTO spaces(id_room,id_space_type,name,capacity) VALUES (1,1,'S1',2),(1,1,'S2',2),(1,1,'S3',1),(2,1,'S4',1);
INSERT INTO opening_hours(id_building,weekday,opens_at,closes_at,valid_from) SELECT 1,d,'08:00','20:00','2026-01-01' FROM generate_series(1,7) d;
INSERT INTO opening_hours(id_building,weekday,opens_at,closes_at,valid_from) SELECT 2,d,'00:00','24:00','2026-01-01' FROM generate_series(1,7) d;
INSERT INTO space_token_costs VALUES (1,1,'2026-01-01'),(2,1,'2026-01-01'),(3,1,'2026-01-01'),(4,1,'2026-01-01');
INSERT INTO currencies(id_currency) VALUES ('PLN');
INSERT INTO tiers(name,position) VALUES ('Personal',1),('Professional',2);
INSERT INTO token_prices(id_currency,price,valid_from) VALUES ('PLN',2,'2026-01-01');
INSERT INTO tier_prices(id_tier,id_currency,price,valid_from) VALUES (1,'PLN',100,'2026-01-01'),(2,'PLN',200,'2026-01-01');
INSERT INTO tier_allowances(id_tier,tokens,valid_from) VALUES (1,600,'2026-01-01'),(2,1200,'2026-01-01');
INSERT INTO company_roles(name) VALUES ('employee');
INSERT INTO company_roles(name,id_inherits_from_company_role) VALUES ('manager',1);
INSERT INTO company_roles(name,id_inherits_from_company_role) VALUES ('owner',2);
INSERT INTO company_permissions(code) VALUES ('member.invite'),('member.remove'),('manager.assign'),('ownership.transfer'),('group.manage'),('request.decide'),('access.grant'),('reservation.book_direct'),('subscription.manage'),('company.manage'),('balance.view');
INSERT INTO company_role_permissions SELECT 2, id_company_permission FROM company_permissions WHERE code IN ('member.invite','group.manage','request.decide','access.grant','reservation.book_direct','subscription.manage','balance.view');
INSERT INTO company_role_permissions SELECT 3, id_company_permission FROM company_permissions WHERE code IN ('member.remove','manager.assign','ownership.transfer','company.manage');
INSERT INTO staff_permissions(code,is_building_level) VALUES ('invoice.issue',false),('reservation.cancel',true),('reservation.cancel_any',false),('space.enter',true),('space.enter_any',false),
('building.create',false),('building.manage',true),('building.manage_any',false),('space.manage',true),('space.manage_any',false),('space_type.manage',false),('space.price',true),('space.price_any',false),('space.out_of_order',true),('space.out_of_order_any',false),
('price.manage',false),('tier.manage',false),('currency.manage',false),('staff.manage',false),('staff.pay',false),('client.block',false),('company_owner.reassign',false),('settings.manage',false),('layout.manage',true),('layout.manage_any',false),('staff_role.manage',false),('company_role.manage',false);
INSERT INTO staff_roles(name) VALUES ('system admin'),('desk'),('building manager');
INSERT INTO staff_role_permissions SELECT 1, id_staff_permission FROM staff_permissions WHERE NOT is_building_level ON CONFLICT DO NOTHING;
INSERT INTO staff_role_permissions SELECT 3, id_staff_permission FROM staff_permissions WHERE code IN ('building.manage','space.manage','space.out_of_order');
INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,starts_at) VALUES (1,1,'2026-01-01'),(2,2,'2026-01-01');
INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,id_building,starts_at) VALUES (3,3,1,'2026-01-01');
COMMIT;
CREATE FUNCTION pg_temp.t(d int, h int, tz text DEFAULT 'Europe/Warsaw') RETURNS timestamptz LANGUAGE sql AS $$ SELECT ((current_date + d) + make_time(h,0,0)) AT TIME ZONE tz $$;
CREATE FUNCTION pg_temp.u(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT id_user_account FROM user_accounts WHERE username = n $$;
CREATE FUNCTION pg_temp.bal(n text) RETURNS integer LANGUAGE sql AS $$ SELECT token_balance FROM clients c WHERE id_client = coalesce((SELECT id_client FROM user_accounts WHERE username = n),(SELECT id_client FROM companies WHERE name = n)) $$;
CREATE FUNCTION pg_temp.left_(n text) RETURNS integer LANGUAGE sql AS $$ SELECT allowance_available((SELECT id_client FROM user_accounts WHERE username = n), now()) $$;
CREATE FUNCTION pg_temp.m(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT max(id_membership) FROM memberships WHERE id_user_account = pg_temp.u(n) $$;
CREATE FUNCTION pg_temp.res(s bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_reservation FROM single_reservations WHERE id_single_reservation = s $$;
CREATE FUNCTION pg_temp.first(p bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_single_reservation FROM single_reservations WHERE id_periodic_reservation = p ORDER BY starts_at LIMIT 1 $$;
CREATE FUNCTION pg_temp.cl(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT id_client FROM user_accounts WHERE username = n $$;
CREATE FUNCTION pg_temp.cc(c bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_client FROM companies WHERE id_company = c $$;
\echo ### accounts
CALL register_user('anna','Anna','anna@x.pl','+48 1','secret123',NULL,NULL) \gset anna_
CALL register_user('bartek','Bartek','bartek@x.pl','+48 2','secret123',NULL,NULL) \gset bart_
CALL register_user('cara','Cara','cara@x.pl','+48 3','secret123',NULL,NULL) \gset cara_
CALL register_user('dan','Dan','dan@x.pl','+48 4','secret123',NULL,NULL) \gset dan_
CALL register_user('eve','Eve','eve@x.pl','+48 5','secret123',NULL,NULL) \gset eve_
CALL verify_email('anna@x.pl', :'anna_p_code', NULL);
CALL verify_email('bartek@x.pl', :'bart_p_code', NULL);
CALL verify_email('cara@x.pl', :'cara_p_code', NULL);
CALL verify_email('dan@x.pl', :'dan_p_code', NULL);
CALL verify_email('eve@x.pl', :'eve_p_code', NULL);
CALL log_in('anna','secret123',NULL) \gset a_
CALL log_in('bartek','secret123',NULL) \gset b_
CALL log_in('cara','secret123',NULL) \gset c_
CALL log_in('dan','secret123',NULL) \gset d_
CALL log_in('eve','secret123',NULL) \gset e_
CALL staff_log_in('admin@x.pl','adminpass1',NULL) \gset s1_
CALL staff_log_in('desk@x.pl','deskpass1',NULL) \gset s2_
\set A :'a_p_token'
\set B :'b_p_token'
\set C :'c_p_token'
\set D :'d_p_token'
\set E :'e_p_token'
\set S1 :'s1_p_token'
\set S2 :'s2_p_token'
CALL staff_log_in('mgr@x.pl','mgrpass12',NULL) \gset s3_
\set M :'s3_p_token'

CREATE FUNCTION pg_temp.shift(p_client bigint, p_by interval) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    SET session_replication_role = replica;
    UPDATE subscriptions SET starts_at = starts_at - p_by, ends_at = ends_at - p_by WHERE id_client = p_client;
    UPDATE subscription_periods p SET starts_at = p.starts_at - p_by FROM subscriptions s WHERE s.id_subscription = p.id_subscription AND s.id_client = p_client;
    UPDATE payments y SET period_starts_at = period_starts_at - p_by, due_on = (due_on - p_by)::date FROM subscriptions s WHERE s.id_subscription = y.id_subscription AND s.id_client = p_client;
    SET session_replication_role = origin;
END $$;
CREATE FUNCTION pg_temp.replica(p_sql text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    SET session_replication_role = replica;
    EXECUTE p_sql;
    SET session_replication_role = origin;
END $$;
CALL save_payment_method(:A, NULL, 'pm_a', '1111') \gset pma_
CALL save_payment_method(:B, NULL, 'pm_b', '2222') \gset pmb_

\echo ### bill_due_periods and fail_stale_payments
CALL start_subscription(:A, NULL, 1, 'PLN', :pma_p_id_payment_method) \gset sa_
CALL record_payment_result(:sa_p_id_payment, true, 'a1');
CALL start_subscription(:B, NULL, 2, 'PLN', :pmb_p_id_payment_method) \gset sb_
CALL record_payment_result(:sb_p_id_payment, true, 'b1');
CALL end_subscription(:B, NULL);
SELECT pg_temp.shift(pg_temp.cl('anna'), interval '31 days');
SELECT pg_temp.shift(pg_temp.cl('bartek'), interval '31 days');
\echo #ACCEPT the job bills anna once, not bartek who cancelled
CALL bill_due_periods(500, NULL);
CALL bill_due_periods(500, NULL);
SELECT 'billed', s.id_client = pg_temp.cl('anna'), y.amount, y.status, y.period_starts_at = s.starts_at + s.period_length FROM payments y JOIN subscriptions s USING (id_subscription) WHERE y.period_starts_at > s.starts_at;
\echo #ACCEPT a stale period payment fails and ends the subscription as unpaid
SELECT pg_temp.replica('UPDATE payments SET due_on = current_date - 4 WHERE status = ''pending''');
CALL fail_stale_payments(500, NULL);
SELECT 'stale', (SELECT string_agg(status::text, ',') FROM payments WHERE id_subscription = (SELECT max(id_subscription) FROM subscriptions WHERE id_client = pg_temp.cl('anna'))), end_reason FROM subscriptions WHERE id_client = pg_temp.cl('anna');
\echo #ACCEPT a payment pending for 2 days stays
CALL buy_tokens(:D, NULL, 'PLN', 10) \gset dt_
SELECT pg_temp.replica('UPDATE payments SET due_on = current_date - 2 WHERE status = ''pending''');
CALL fail_stale_payments(500, NULL);
SELECT 'fresh', status FROM payments WHERE id_payment = :dt_p_id_payment;

\echo ### expire_unpaid_repeats
CALL buy_tokens(:E, NULL, 'PLN', 240) \gset et_
CALL record_payment_result(:et_p_id_payment, true, 'e1');
CALL create_periodic(:E, NULL, 3, 6, '10:00', '11:00', current_date, NULL) \gset ep_
SELECT 'unpaid made', create_repeats(:ep_p_id_periodic_reservation, now() + interval '35 days');
SELECT pg_temp.replica('UPDATE periodic_reservations SET status_changed_at = now() - interval ''13 days'' WHERE status = ''payment_overdue''');
\echo #ACCEPT after 13 days nothing expires
CALL expire_unpaid_repeats(500, NULL);
SELECT 'after 13 days', string_agg(status::text, ',' ORDER BY starts_at) FROM single_reservations WHERE id_periodic_reservation = :ep_p_id_periodic_reservation;
\echo #REFUSE expiring by hand before the grace ends
UPDATE single_reservations SET status = 'expired' WHERE status = 'unpaid';
SELECT pg_temp.replica('UPDATE periodic_reservations SET status_changed_at = now() - interval ''15 days'' WHERE status = ''payment_overdue''');
\echo #ACCEPT after 15 days the unpaid repeat expires and the periodic ends, paid repeats stay
CALL expire_unpaid_repeats(500, NULL);
SELECT 'after 15 days', (SELECT string_agg(status::text, ',' ORDER BY starts_at) FROM single_reservations WHERE id_periodic_reservation = :ep_p_id_periodic_reservation), status FROM periodic_reservations WHERE id_periodic_reservation = :ep_p_id_periodic_reservation;

\echo ### create_due_repeats and end_finished_periodics
CALL buy_tokens(:C, NULL, 'PLN', 1000) \gset ct_
CALL record_payment_result(:ct_p_id_payment, true, 'c1');
CALL create_periodic(:C, NULL, 2, 4, '10:00', '11:00', current_date, NULL) \gset cp_
SELECT 'repeats at start', count(*) FROM single_reservations WHERE id_periodic_reservation = :cp_p_id_periodic_reservation;
\echo #ACCEPT the job adds nothing while repeats reach 28 days ahead
CALL create_due_repeats(500, NULL);
SELECT pg_temp.replica(format('UPDATE single_reservations SET starts_at = starts_at - interval ''14 days'', ends_at = ends_at - interval ''14 days'' WHERE id_periodic_reservation = %s', :cp_p_id_periodic_reservation));
SELECT pg_temp.replica(format('UPDATE periodic_reservations SET starts_on = starts_on - 14 WHERE id_periodic_reservation = %s', :cp_p_id_periodic_reservation));
\echo #ACCEPT two weeks later the job adds the next two repeats
CALL create_due_repeats(500, NULL);
SELECT 'repeats later', count(*), max(starts_at) <= now() + interval '28 days' FROM single_reservations WHERE id_periodic_reservation = :cp_p_id_periodic_reservation;
\echo #ACCEPT a periodic whose end date passed is ended
SELECT pg_temp.replica(format('UPDATE periodic_reservations SET ends_on = current_date - 1 WHERE id_periodic_reservation = %s', :cp_p_id_periodic_reservation));
CALL end_finished_periodics(500, NULL);
SELECT 'ended', status FROM periodic_reservations WHERE id_periodic_reservation = :cp_p_id_periodic_reservation;

\echo ### complete_past_reservations
\echo #ACCEPT past confirmed singles become completed, future ones stay
CALL complete_past_reservations(5000, NULL);
SELECT 'statuses', string_agg(status::text || ':' || n, ',' ORDER BY status::text) FROM (SELECT status, count(*) n FROM single_reservations GROUP BY 1) x;
SELECT 'past confirmed left', count(*) FROM single_reservations WHERE status = 'confirmed' AND ends_at <= now();
\echo #REFUSE the no-show status is gone
UPDATE single_reservations SET status = 'no_show' WHERE false;

\echo ### delete_unverified_accounts
CALL register_user('ghost','G','ghost@x.pl','+48 7','secret123',NULL,NULL) \gset g1_
CALL register_user('ghost2','G','ghost2@x.pl','+48 7','secret123',NULL,NULL) \gset g2_
CALL register_user('ghost3','G','ghost3@x.pl','+48 7','secret123',NULL,NULL) \gset g3_
SELECT pg_temp.replica('UPDATE user_accounts SET created_at = now() - interval ''15 days'' WHERE username IN (''ghost'', ''ghost2'')');
INSERT INTO payment_methods (id_client, provider_reference, card_last4) VALUES (pg_temp.cl('ghost2'), 'pm_g2', '3333');
\echo #ACCEPT the old account goes, the one with data and the new one stay
CALL delete_unverified_accounts(500, NULL);
SELECT 'accounts left', string_agg(username, ',' ORDER BY username) FROM user_accounts WHERE username LIKE 'ghost%';
SELECT 'clients without account', count(*) FROM clients c WHERE NOT EXISTS (SELECT 1 FROM user_accounts u WHERE u.id_client = c.id_client) AND NOT EXISTS (SELECT 1 FROM companies k WHERE k.id_client = c.id_client);

\echo ### invitations
CALL create_company(:A,'Comp','Comp sp. z o.o.','comp@x.pl',NULL) \gset co_
\echo #REFUSE inviting an unverified account or an unknown email
CALL invite_member(:A, :co_p_id_company, 'ghost3@x.pl', company_role('employee'));
CALL invite_member(:A, :co_p_id_company, 'nobody@x.pl', company_role('employee'));
\echo #ACCEPT inviting a verified user
CALL invite_member(:A, :co_p_id_company, 'dan@x.pl', company_role('employee')) \gset iv_
CALL answer_invitation(:D, :iv_p_id_invitation, true);

\echo ### grandfathered subscriptions

CALL save_payment_method(:C, NULL, 'pm_c', '4444') \gset pmc_
CALL start_subscription(:C, NULL, 2, 'PLN', :pmc_p_id_payment_method) \gset sc_
CALL record_payment_result(:sc_p_id_payment, true, 'c2');
CALL retire_tier(:S1, 2, current_date);
\echo #REFUSE a new subscription on the retired tier
CALL start_subscription(:D, NULL, 2, 'PLN', NULL);
\echo #REFUSE cleanup by desk staff, of a tier not retired, with both kinds
CALL end_grandfathered_subscriptions(:S2, 2, NULL);
CALL end_grandfathered_subscriptions(:S1, 1, NULL);
CALL end_grandfathered_subscriptions(:S1, 2, 'PLN');
\echo #ACCEPT cleanup ends cara at the end of her paid period
CALL end_grandfathered_subscriptions(:S1, 2, NULL);
SELECT 'grandfathered', end_reason, ends_at = starts_at + period_length FROM subscriptions WHERE id_client = pg_temp.cl('cara');

\echo ### settings and run_jobs
\echo #REFUSE grace as long as the lead time, or a lead time shorter than the grace
CALL set_setting(:S1, 'repeat_grace', '28 days');
CALL set_setting(:S1, 'repeat_lead_time', '10 days');
\echo #ACCEPT a longer lead time, and run_jobs reports
CALL set_setting(:S1, 'repeat_lead_time', '35 days');
CALL run_jobs(NULL);
