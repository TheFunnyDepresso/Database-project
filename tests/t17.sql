\set ON_ERROR_STOP 1
BEGIN;
CREATE TEMP TABLE IF NOT EXISTS _rs(id_reservation bigint, id_space bigint);
INSERT INTO buildings(name,address,time_zone) VALUES ('B1','A1','Europe/Warsaw');
INSERT INTO floors(id_building,floor_number) VALUES (1,0);
INSERT INTO rooms(id_floor,room_number) VALUES (1,'1');
INSERT INTO space_types(name) VALUES ('desk');
INSERT INTO spaces(id_room,id_space_type,name,capacity) VALUES (1,1,'S1',2),(1,1,'S2',2);
INSERT INTO opening_hours(id_building,weekday,opens_at,closes_at,valid_from) SELECT 1,d,'08:00','20:00','2026-01-01' FROM generate_series(1,7) d;
INSERT INTO space_token_costs VALUES (1,1,'2026-01-01'),(2,0,'2026-01-01');
INSERT INTO currencies(id_currency) VALUES ('PLN');
INSERT INTO tiers(name,position) VALUES ('Personal',1);
INSERT INTO token_prices(id_currency,price,valid_from) VALUES ('PLN',2,'2026-01-01');
INSERT INTO tier_prices(id_tier,id_currency,price,valid_from) VALUES (1,'PLN',100,'2026-01-01');
INSERT INTO tier_allowances(id_tier,tokens,valid_from) VALUES (1,600,'2026-01-01');
INSERT INTO company_roles(name) VALUES ('employee'); INSERT INTO company_roles(name,id_inherits_from_company_role) VALUES ('manager',1); INSERT INTO company_roles(name,id_inherits_from_company_role) VALUES ('owner',2);
INSERT INTO company_permissions(code) VALUES ('access.grant'); INSERT INTO company_role_permissions VALUES (2,1);
INSERT INTO staff_roles(name) VALUES ('system admin');
INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('Admin','a@x.pl','\x00','2026-01-01','h');
INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,starts_at) VALUES (1,1,'2026-01-01');
SELECT set_config('app.id_staff_member','1',true);
INSERT INTO clients DEFAULT VALUES; INSERT INTO user_accounts(id_client,username,full_name,email,phone_number,password_hash) VALUES (1,'anna','A','anna@x.pl','1','h');
INSERT INTO clients DEFAULT VALUES; INSERT INTO user_accounts(id_client,username,full_name,email,phone_number,password_hash) VALUES (2,'bartek','B','b@x.pl','1','h');
INSERT INTO clients DEFAULT VALUES; INSERT INTO companies(id_client,name,billing_data,email) VALUES (3,'C','bd','c@x.pl');
INSERT INTO clients DEFAULT VALUES; INSERT INTO user_accounts(id_client,username,full_name,email,phone_number,password_hash) VALUES (4,'guest','G','g@x.pl','1','h');
INSERT INTO memberships(id_user_account,id_company,joined_on) VALUES (2,1,'2026-01-01');
INSERT INTO membership_roles(id_membership,id_company_role,id_made_by_user_account,effective_at) VALUES (1,3,2,'2026-01-01');
INSERT INTO payment_methods(id_client,provider_reference) VALUES (1,'p1');
INSERT INTO subscriptions(id_tier,id_client,id_payment_method,id_currency) VALUES (1,1,1,'PLN');
INSERT INTO payments(amount,id_currency,due_on,id_subscription,period_starts_at) VALUES (100,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1));
UPDATE payments SET status='paid', paid_on=current_date, provider_transaction_no='t1' WHERE id_payment=1;
INSERT INTO token_purchases(id_client,id_currency,token_count,unit_price,total) VALUES (1,'PLN',100,0,0);
INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (200,'PLN',current_date,1);
UPDATE payments SET status='paid', paid_on=current_date, provider_transaction_no='t2' WHERE id_payment=2;
SET CONSTRAINTS ALL IMMEDIATE; SET CONSTRAINTS ALL DEFERRED;
INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1);
INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES (1,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '12:00') AT TIME ZONE 'Europe/Warsaw',120,60,60,(SELECT id_space FROM _rs WHERE id_reservation = 1));
INSERT INTO token_balance_entries(id_single_reservation,token_change) VALUES (1,-60);
\echo === BASE OK
\set ON_ERROR_STOP 0
\echo #ACCEPT any setting value
SAVEPOINT a; UPDATE settings SET value='2 hours' WHERE code='access_token_lifetime'; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE a zero setting
SAVEPOINT a; UPDATE settings SET value='0 minutes' WHERE code='access_token_lifetime'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE a negative setting
SAVEPOINT a; UPDATE settings SET value='-720 hours' WHERE code='subscription_period'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE deleting a setting
SAVEPOINT a; DELETE FROM settings WHERE code='repeat_grace'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE renaming a setting
SAVEPOINT a; UPDATE settings SET code='grace' WHERE code='repeat_grace'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE reading an unknown setting
SAVEPOINT a; SELECT setting('no_such_setting'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT changing a setting is logged and used for new tokens
SAVEPOINT a; UPDATE settings SET value='30 minutes' WHERE code='access_token_lifetime'; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,'t30',now()+interval '30 minutes'); SELECT 'history', count(*) FROM change_history_entries WHERE changed_table='settings'; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE old lifetime after the setting changed
SAVEPOINT a; UPDATE settings SET value='30 minutes' WHERE code='access_token_lifetime'; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,'t20',now()+interval '20 minutes'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT a subscription copies the period length
SAVEPOINT a; SELECT 'period length', period_length FROM subscriptions WHERE id_subscription=1; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT a new period length applies only to new subscriptions
SAVEPOINT a; UPDATE settings SET value='240 hours' WHERE code='subscription_period'; UPDATE subscriptions SET ends_at=now(), end_reason='tier_change'; INSERT INTO subscriptions(id_tier,id_client,id_payment_method,id_currency) VALUES (1,1,1,'PLN'); SELECT 'lengths', string_agg(period_length::text, ', ' ORDER BY id_subscription) FROM subscriptions; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE changing the period length of a subscription
SAVEPOINT a; UPDATE subscriptions SET period_length='240 hours'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT starting a user session
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=1; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now()-interval '1 day',now()+interval '1 hour'); SELECT 'session', start_user_session('abc'), current_user_account(); SELECT 'slid to', expires_at - now() FROM user_sessions; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE unknown session token
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=1; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now()-interval '1 day',now()+interval '1 hour'); SELECT start_user_session('xyz'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE expired session
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=1; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now()-interval '2 days',now()-interval '1 day'); SELECT start_user_session('abc'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE revoked session
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=1; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now()-interval '1 day',now()+interval '1 hour'); UPDATE user_sessions SET revoked_at=now(); SELECT start_user_session('abc'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE unverified account acting
SAVEPOINT a; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now(),now()+interval '1 hour'); SELECT start_user_session('abc'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT unverified account verifying
SAVEPOINT a; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now(),now()+interval '1 hour'); SELECT 'verify', start_user_session('abc', true); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE blocked account
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=1; INSERT INTO user_sessions(id_user_account,token_hash,issued_at,expires_at) VALUES (1,token_hash('abc'),now()-interval '1 day',now()+interval '1 hour'); UPDATE user_accounts SET status='blocked' WHERE id_user_account=1; SELECT start_user_session('abc'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE no session started
SAVEPOINT a; SELECT set_config('app.id_user_account','',true); SELECT current_user_account(); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT starting a staff session
SAVEPOINT a; INSERT INTO staff_sessions(id_staff_member,token_hash,expires_at) VALUES (1,token_hash('s1'),now()+interval '1 hour'); SELECT 'staff session', start_staff_session('s1'), current_staff_member(); SELECT 'slid to', expires_at - now() FROM staff_sessions; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE staff no longer employed
SAVEPOINT a; INSERT INTO staff_sessions(id_staff_member,token_hash,expires_at) VALUES (1,token_hash('s1'),now()+interval '1 hour'); SET session_replication_role=replica; UPDATE staff_members SET employed_until=current_date-1; SET session_replication_role=origin; SELECT start_staff_session('s1'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT new tokens are long and random
SAVEPOINT a; SELECT 'token', length(new_token()), new_token() <> new_token(); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT company permissions
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account IN (2,3); SELECT 'company perm', company_has_permission(2,1,'access.grant'), company_has_permission(3,1,'access.grant'), company_has_permission(1,1,'access.grant'); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT blocked company has no permissions
SAVEPOINT a; UPDATE user_accounts SET status='active' WHERE id_user_account=2; UPDATE companies SET status='blocked'; SELECT 'blocked company', company_has_permission(2,1,'access.grant'); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT staff permissions by building
SAVEPOINT a; INSERT INTO buildings(name,address,time_zone) VALUES ('B2','A2','Europe/Warsaw'); INSERT INTO staff_permissions(code,is_building_level) VALUES ('space.manage',true),('space.manage_any',false),('price.manage',false); INSERT INTO staff_roles(name) VALUES ('building manager'),('regional manager'); INSERT INTO staff_role_permissions SELECT r.id_staff_role, p.id_staff_permission FROM staff_roles r, staff_permissions p WHERE (r.name, p.code) IN (('building manager','space.manage'),('regional manager','space.manage_any')); INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('M','m@x.pl','\x00','2026-01-01','h'),('R','r@x.pl','\x00','2026-01-01','h'); INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,id_building) SELECT m.id_staff_member, r.id_staff_role, CASE WHEN m.name='M' THEN 1 END FROM staff_members m JOIN staff_roles r ON r.name = CASE m.name WHEN 'M' THEN 'building manager' ELSE 'regional manager' END WHERE m.name IN ('M','R'); SELECT 'staff perm', staff_has_permission((SELECT id_staff_member FROM staff_members WHERE name='M'),'space.manage',1), staff_has_permission((SELECT id_staff_member FROM staff_members WHERE name='M'),'space.manage',(SELECT max(id_building) FROM buildings)), staff_has_permission((SELECT id_staff_member FROM staff_members WHERE name='R'),'space.manage',(SELECT max(id_building) FROM buildings)), staff_has_permission((SELECT id_staff_member FROM staff_members WHERE name='M'),'price.manage'); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT ended assignment gives no permission
SAVEPOINT a; INSERT INTO buildings(name,address,time_zone) VALUES ('B2','A2','Europe/Warsaw'); INSERT INTO staff_permissions(code,is_building_level) VALUES ('space.manage',true),('space.manage_any',false),('price.manage',false); INSERT INTO staff_roles(name) VALUES ('building manager'),('regional manager'); INSERT INTO staff_role_permissions SELECT r.id_staff_role, p.id_staff_permission FROM staff_roles r, staff_permissions p WHERE (r.name, p.code) IN (('building manager','space.manage'),('regional manager','space.manage_any')); INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('M','m@x.pl','\x00','2026-01-01','h'),('R','r@x.pl','\x00','2026-01-01','h'); INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,id_building) SELECT m.id_staff_member, r.id_staff_role, CASE WHEN m.name='M' THEN 1 END FROM staff_members m JOIN staff_roles r ON r.name = CASE m.name WHEN 'M' THEN 'building manager' ELSE 'regional manager' END WHERE m.name IN ('M','R'); UPDATE staff_role_assignments SET ends_at=now() WHERE id_staff_member=(SELECT id_staff_member FROM staff_members WHERE name='M'); SELECT 'ended role', staff_has_permission((SELECT id_staff_member FROM staff_members WHERE name='M'),'space.manage',1); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT price lookups
SAVEPOINT a; SELECT 'prices', token_price('PLN',current_date), tier_price(1,'PLN',current_date), tier_allowance(1,current_date), token_cost(1, now(), now()+interval '2 hours'), token_price('PLN','2025-01-01') IS NULL; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT splitting a cost
SAVEPOINT a; SELECT 'split', (split_cost(1, now()+interval '1 day', 500)).*; SELECT 'split big', (split_cost(1, now()+interval '1 day', 700)).*; SELECT 'split no subscription', (split_cost(2, now()+interval '1 day', 60)).*; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT free spaces
SAVEPOINT a; SELECT 'free', space_is_free(1,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw'), space_is_free(2,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw'), (SELECT string_agg(x::text, ',') FROM free_spaces(1,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw') x); SELECT 'problem', (booking_problem(1,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw',NULL,NULL)).rule; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT door checks
SAVEPOINT a; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,token_hash('door'),now()+interval '20 minutes'); SELECT 'no booking', entry_problem('door',2); SET session_replication_role=replica; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part,status) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,date_trunc('hour', now()),date_trunc('hour', now())+interval '1 hour',0,0,0,'confirmed'); SET session_replication_role=origin; SELECT 'own booking', coalesce(entry_problem('door',2),'ok'), entry_problem('wrong',2), coalesce(entry_problem('door',2,'out'),'ok'); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT capacity
SAVEPOINT a; SET session_replication_role=replica; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part,status) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,date_trunc('hour', now()),date_trunc('hour', now())+interval '1 hour',0,0,0,'confirmed'); SET session_replication_role=origin; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,token_hash('door'),now()+interval '20 minutes'); INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (2,token_hash('d2'),now()+interval '20 minutes'),(3,token_hash('d3'),now()+interval '20 minutes'); INSERT INTO access_grants(id_reservation,id_receiver_user_account,starts_at,ends_at) VALUES ((SELECT max(id_reservation) FROM reservations),2,now()-interval '1 minute',now()+interval '50 minutes'),((SELECT max(id_reservation) FROM reservations),3,now()-interval '1 minute',now()+interval '50 minutes'); INSERT INTO entry_logs(id_access_token,id_space,direction) SELECT id_access_token,2,'in' FROM access_tokens WHERE id_user_account IN (1,2); SELECT 'inside', people_inside(2), coalesce(entry_problem('d3',2),'ok'); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT staff entry
SAVEPOINT a; INSERT INTO buildings(name,address,time_zone) VALUES ('B2','A2','Europe/Warsaw'); INSERT INTO staff_permissions(code,is_building_level) VALUES ('space.manage',true),('space.manage_any',false),('price.manage',false); INSERT INTO staff_roles(name) VALUES ('building manager'),('regional manager'); INSERT INTO staff_role_permissions SELECT r.id_staff_role, p.id_staff_permission FROM staff_roles r, staff_permissions p WHERE (r.name, p.code) IN (('building manager','space.manage'),('regional manager','space.manage_any')); INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('M','m@x.pl','\x00','2026-01-01','h'),('R','r@x.pl','\x00','2026-01-01','h'); INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,id_building) SELECT m.id_staff_member, r.id_staff_role, CASE WHEN m.name='M' THEN 1 END FROM staff_members m JOIN staff_roles r ON r.name = CASE m.name WHEN 'M' THEN 'building manager' ELSE 'regional manager' END WHERE m.name IN ('M','R'); INSERT INTO staff_permissions(code,is_building_level) VALUES ('space.enter',true); INSERT INTO staff_role_permissions SELECT id_staff_role, (SELECT id_staff_permission FROM staff_permissions WHERE code='space.enter') FROM staff_roles WHERE name='building manager'; INSERT INTO access_tokens(id_staff_member,token_hash,expires_at) SELECT id_staff_member, token_hash(CASE name WHEN 'M' THEN 'st' ELSE 'st3' END), now()+interval '20 minutes' FROM staff_members WHERE name IN ('M','R'); SELECT 'staff door', coalesce(entry_problem('st',1),'ok'), entry_problem('st3',1); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
ROLLBACK;
