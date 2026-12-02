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
\echo #REFUSE 1 confirmed single with bought tokens but no token entry
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1,((current_date+5)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+5)+time '11:00') AT TIME ZONE 'Europe/Warsaw',60,0,60); SET CONSTRAINTS ALL IMMEDIATE; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 1b cancelled single keeping its tokens
SAVEPOINT a; SET session_replication_role = replica; UPDATE single_reservations SET status='cancelled', cancelled_at=now() WHERE id_single_reservation=1; SET session_replication_role = origin; UPDATE single_reservations SET bought_part=bought_part WHERE id_single_reservation=1; SET CONSTRAINTS ALL IMMEDIATE; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 2 token cost not matching the space price
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1,((current_date+5)+time '12:00') AT TIME ZONE 'Europe/Warsaw',((current_date+5)+time '13:00') AT TIME ZONE 'Europe/Warsaw',1,1,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 2b space with no token cost
SAVEPOINT a; INSERT INTO spaces(id_room,id_space_type,name,capacity) VALUES (1,1,'S3',2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),(SELECT max(id_space) FROM spaces),((current_date+5)+time '12:00') AT TIME ZONE 'Europe/Warsaw',((current_date+5)+time '13:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 3 changing token parts without changing the time
SAVEPOINT a; UPDATE single_reservations SET allowance_part=0, bought_part=120 WHERE id_single_reservation=1; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 4 moving a subscription start
SAVEPOINT a; UPDATE subscriptions SET starts_at=now()-interval '5 days'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 4b changing a subscription tier
SAVEPOINT a; INSERT INTO tiers(name,position) VALUES ('Pro',2); INSERT INTO tier_prices(id_tier,id_currency,price,valid_from) VALUES ((SELECT max(id_tier) FROM tiers),'PLN',200,'2026-01-01'); UPDATE subscriptions SET id_tier=(SELECT max(id_tier) FROM tiers); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 5 subscription with a payment method of another client
SAVEPOINT a; INSERT INTO payment_methods(id_client,provider_reference) VALUES (2,'p2'); UPDATE subscriptions SET id_payment_method=(SELECT max(id_payment_method) FROM payment_methods); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 6 booking a retired space
SAVEPOINT a; UPDATE spaces SET retired_on=current_date WHERE id_space=1; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1,((current_date+6)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+6)+time '11:00') AT TIME ZONE 'Europe/Warsaw',60,60,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 6b booking in a retired building
SAVEPOINT a; UPDATE buildings SET retired_on=current_date+3; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,((current_date+6)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+6)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 6c periodic reservation on a retired space
SAVEPOINT a; UPDATE spaces SET retired_on=current_date WHERE id_space=2; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date+1,extract(isodow from current_date+8)::int); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 7 booking in the past
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,((current_date+-3)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+-3)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 8 repeat at a time not matching its periodic reservation
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,extract(isodow from current_date+8)::int); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+8)+time '15:00') AT TIME ZONE 'Europe/Warsaw',((current_date+8)+time '16:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 8b repeat on the wrong weekday
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,extract(isodow from current_date+8)::int); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+9)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+9)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 8c moving a repeat
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,extract(isodow from current_date+8)::int); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+8)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+8)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); UPDATE single_reservations SET starts_at=starts_at+interval '1 hour', ends_at=ends_at+interval '1 hour' WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 9 repeat for an ended periodic reservation
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,extract(isodow from current_date+8)::int); UPDATE periodic_reservations SET status='ended', ends_on=current_date+20 WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+8)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+8)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 9b repeat after the end date of the periodic reservation
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,ends_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,current_date+3,extract(isodow from current_date+8)::int); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+8)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+8)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 10 completing a booking before it ended
SAVEPOINT a; UPDATE single_reservations SET status='completed' WHERE id_single_reservation=1; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 11 access token valid for a day
SAVEPOINT a; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,'tok',now()+interval '1 day'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 11b revoking a token twice
SAVEPOINT a; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,'tok',now()+interval '20 minutes'); UPDATE access_tokens SET revoked_at=now(); UPDATE access_tokens SET revoked_at=now()+interval '1 minute'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 12 one-time code valid for a year
SAVEPOINT a; INSERT INTO one_time_codes(id_user_account,purpose,code_hash,expires_at) VALUES (1,'email_verification','h',now()+interval '1 year'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 12b password reset code valid for 24 hours
SAVEPOINT a; INSERT INTO one_time_codes(id_user_account,purpose,code_hash,expires_at) VALUES (1,'password_reset','h',now()+interval '24 hours'); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 12c using a code twice
SAVEPOINT a; INSERT INTO one_time_codes(id_user_account,purpose,code_hash,expires_at) VALUES (1,'password_reset','h',now()+interval '30 minutes'); UPDATE one_time_codes SET used_at=now(); UPDATE one_time_codes SET used_at=now()+interval '1 minute'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 13 group member who is not a company member
SAVEPOINT a; INSERT INTO user_groups(id_company,id_created_by_user_account,name,created_on) VALUES (1,2,'G',current_date); INSERT INTO group_memberships(id_user_group,id_user_account) VALUES ((SELECT max(id_user_group) FROM user_groups),3); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE 14 invitation to an existing member by email
SAVEPOINT a; INSERT INTO invitations(id_company,id_sender_user_account,id_recipient_user_account,id_company_role) VALUES (1,2,(SELECT id_user_account FROM user_accounts WHERE lower(email) = 'b@x.pl'),1); SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT A moving a booking keeping its length
SAVEPOINT a; UPDATE single_reservations SET starts_at=starts_at+interval '3 hours', ends_at=ends_at+interval '3 hours' WHERE id_single_reservation=1; SET CONSTRAINTS ALL IMMEDIATE; SELECT 'allowance', allowance_left FROM subscription_periods; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT B extending a booking with more allowance
SAVEPOINT a; UPDATE single_reservations SET ends_at=ends_at+interval '1 hour', token_cost=180, allowance_part=120 WHERE id_single_reservation=1; SET CONSTRAINTS ALL IMMEDIATE; SELECT 'allowance', allowance_left FROM subscription_periods; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT C extending a booking with more tokens
SAVEPOINT a; UPDATE single_reservations SET ends_at=ends_at+interval '1 hour', token_cost=180, allowance_part=90, bought_part=90 WHERE id_single_reservation=1; INSERT INTO token_balance_entries(id_single_reservation,token_change) VALUES (1,-30); SET CONSTRAINTS ALL IMMEDIATE; SELECT 'tokens', token_balance FROM clients WHERE id_client=1; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT D cancelling still returns the tokens
SAVEPOINT a; UPDATE single_reservations SET status='cancelled', cancelled_at=now() WHERE id_single_reservation=1; SET CONSTRAINTS ALL IMMEDIATE; SELECT 'tokens', token_balance FROM clients WHERE id_client=1; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT E a correct repeat
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO periodic_reservations(id_reservation,id_space,start_time,end_time,starts_on,weekday) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,'09:00','10:00',current_date,extract(isodow from current_date+8)::int); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO single_reservations(id_reservation,id_space,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2,(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+8)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+8)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT F a 20-minute token revoked once
SAVEPOINT a; INSERT INTO access_tokens(id_user_account,token_hash,expires_at) VALUES (1,'tok',now()+interval '20 minutes'); UPDATE access_tokens SET revoked_at=now(); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT G a verification code used once
SAVEPOINT a; INSERT INTO one_time_codes(id_user_account,purpose,code_hash,expires_at) VALUES (1,'email_verification','h',now()+interval '24 hours'); UPDATE one_time_codes SET used_at=now(); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT H a company member in a group
SAVEPOINT a; INSERT INTO user_groups(id_company,id_created_by_user_account,name,created_on) VALUES (1,2,'G',current_date); INSERT INTO group_memberships(id_user_group,id_user_account) VALUES ((SELECT max(id_user_group) FROM user_groups),2); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT I switching to another own payment method
SAVEPOINT a; INSERT INTO payment_methods(id_client,provider_reference) VALUES (1,'p9'); UPDATE subscriptions SET id_payment_method=(SELECT max(id_payment_method) FROM payment_methods); SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT J ending a subscription
SAVEPOINT a; UPDATE subscriptions SET ends_at=now(), end_reason='client_cancelled'; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT K invitation to a user who is not a member
SAVEPOINT a; INSERT INTO invitations(id_company,id_sender_user_account,id_recipient_user_account,id_company_role) SELECT 1,2,u.id_user_account,1 FROM user_accounts u WHERE NOT EXISTS (SELECT 1 FROM memberships m WHERE m.id_user_account = u.id_user_account AND m.id_company = 1) LIMIT 1; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
ROLLBACK;
