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
\echo === BASE OK
SELECT 'period', starts_at=now(), allowance_left, price_charged FROM subscription_periods;
SELECT 'snapshot', unit_price, total FROM token_purchases;
SELECT 'balance', token_balance FROM clients WHERE id_client=1;
INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1);
INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES (1,((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '12:00') AT TIME ZONE 'Europe/Warsaw',120,60,60,(SELECT id_space FROM _rs WHERE id_reservation = 1));
INSERT INTO token_balance_entries(id_single_reservation,token_change) VALUES (1,-60);
SELECT 'after booking', (SELECT allowance_left FROM subscription_periods), (SELECT token_balance FROM clients WHERE id_client=1);
\set ON_ERROR_STOP 0
\echo === GROUP 1
SAVEPOINT a; INSERT INTO subscriptions(id_tier,id_client,id_payment_method,id_currency,starts_at,period_length) VALUES (1,1,1,'PLN',now()+interval '5 days','720 hours'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO buildings(name,address,time_zone) VALUES ('B2','A','Asia/Kolkata'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO buildings(name,address,time_zone) VALUES ('B2','A','Europe/Warsw'); ROLLBACK TO a;
SAVEPOINT a; UPDATE buildings SET time_zone='Europe/London'; ROLLBACK TO a;
SAVEPOINT a; UPDATE company_roles SET id_inherits_from_company_role=3 WHERE id_company_role=1; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO clients DEFAULT VALUES; INSERT INTO user_accounts(id_client,username,full_name,email,phone_number,password_hash,status) VALUES (5,'x','X','x@x.pl','1','h','active'); ROLLBACK TO a;
SAVEPOINT a; UPDATE user_accounts SET status='blocked' WHERE id_user_account=1; ROLLBACK TO a;
SAVEPOINT a; UPDATE payments SET status='pending', paid_on=NULL WHERE id_payment=1; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (3); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client,id_made_by_membership) VALUES (1,1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client,id_made_by_membership) VALUES (3,1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); \echo company booking by member ok
ROLLBACK TO a;
SAVEPOINT a; INSERT INTO access_grants(id_reservation,id_receiver_user_account,id_user_group,starts_at,ends_at) VALUES (1,3,NULL,now(),now()+interval '1 hour'); \echo individual grant to guest ok
ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client,id_made_by_membership) VALUES (3,1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO access_grants(id_reservation,id_receiver_user_account,starts_at,ends_at) VALUES ((SELECT max(id_reservation) FROM reservations),3,now(),now()+interval '1 hour'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client,id_made_by_membership) VALUES (3,1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO access_grants(id_reservation,id_receiver_user_account,id_given_by_membership,starts_at,ends_at) VALUES ((SELECT max(id_reservation) FROM reservations),3,1,now(),now()+interval '1 hour'); \echo member grant to guest ok
ROLLBACK TO a;
\echo === GROUP 2
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '13:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+1)+time '12:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '13:00') AT TIME ZONE 'Europe/Warsaw',60,60,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); \echo back-to-back ok
ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+1)+time '19:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '21:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+1)+time '23:00') AT TIME ZONE 'Europe/Warsaw',((current_date+2)+time '01:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO closed_days VALUES (1,current_date+3,'holiday'); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+3)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO out_of_order_periods(id_space,id_staff_member,starts_at) VALUES (2,1,now()); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+3)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'09:00','11:00',current_date,extract(isodow from current_date+7)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations))); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),'10:00','12:00',current_date,extract(isodow from current_date+7)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'09:00','11:00',current_date,extract(isodow from current_date+7)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations))); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+7)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+7)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),'09:00','11:00',current_date,1,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1); INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+7)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+7)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
\echo
SAVEPOINT a; INSERT INTO out_of_order_periods(id_space,id_staff_member,starts_at,ends_at) VALUES (1,1,((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '15:00') AT TIME ZONE 'Europe/Warsaw');
SELECT 'cancelled', status, cancel_reason, (SELECT allowance_left FROM subscription_periods), (SELECT token_balance FROM clients WHERE id_client=1) FROM single_reservations WHERE id_single_reservation=1;
ROLLBACK TO a;
\echo
SAVEPOINT a; INSERT INTO closed_days VALUES (1,current_date+1,'holiday'); SELECT 'closed', status FROM single_reservations WHERE id_single_reservation=1; ROLLBACK TO a;
\echo
SAVEPOINT a; UPDATE single_reservations SET status='cancelled', cancelled_at=now(), id_cancelled_by_user_account=1 WHERE id_single_reservation=1; SELECT 'user cancel', (SELECT allowance_left FROM subscription_periods), (SELECT token_balance FROM clients WHERE id_client=1); ROLLBACK TO a;

\echo
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-2 FROM reservations),'09:00','10:00',current_date,extract(isodow from current_date+2)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-2 FROM reservations)));
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+2)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+2)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations)));
UPDATE single_reservations SET status='cancelled', cancelled_at=now() WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations);
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+2)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+2)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO a;
\echo
SAVEPOINT a; INSERT INTO requests(id_asker_user_account,id_receiver_company) VALUES (2,1); INSERT INTO reservation_requests(id_request,starts_at,ends_at,id_space) VALUES ((SELECT max(id_request) FROM requests),((current_date+4)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+4)+time '11:00') AT TIME ZONE 'Europe/Warsaw',2);
UPDATE requests SET status='granted', decided_at=now(), id_decider_user_account=2 WHERE id_request=(SELECT max(id_request) FROM requests); \echo request granted ok
INSERT INTO reservations(id_client,id_reservation_request) VALUES (3,(SELECT max(id_reservation_request) FROM reservation_requests)); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1,((current_date+4)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+4)+time '11:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); ROLLBACK TO a;
SAVEPOINT a; UPDATE single_reservations SET id_space=2 WHERE id_single_reservation=1; ROLLBACK TO a;
\echo
SAVEPOINT a; SET session_replication_role = replica; INSERT INTO reservations(id_client) VALUES (2); INSERT INTO single_reservations(id_reservation,id_space,starts_at,ends_at,token_cost,allowance_part,bought_part) VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),1,((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '12:00') AT TIME ZONE 'Europe/Warsaw',0,0,0); SET session_replication_role = origin; ROLLBACK TO a;
\echo
SAVEPOINT a; INSERT INTO requests(id_asker_user_account,id_receiver_company) VALUES (2,1); INSERT INTO reservation_requests(id_request,starts_at,ends_at,id_space) VALUES ((SELECT max(id_request) FROM requests),((current_date+1)+time '10:00') AT TIME ZONE 'Europe/Warsaw',((current_date+1)+time '11:00') AT TIME ZONE 'Europe/Warsaw',1);
UPDATE requests SET status='granted', decided_at=now(), id_decider_user_account=2 WHERE id_request=(SELECT max(id_request) FROM requests); ROLLBACK TO a;

\echo
SAVEPOINT a; UPDATE subscriptions SET ends_at=now(), end_reason='tier_change' WHERE id_subscription=1;
INSERT INTO subscriptions(id_tier,id_client,id_payment_method,id_currency) VALUES (1,1,1,'PLN'); SELECT 'tier change same moment', count(*) FROM subscriptions WHERE id_client=1; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO subscriptions(id_tier,id_client,id_payment_method,id_currency) VALUES (1,1,1,'PLN'); ROLLBACK TO a;
SAVEPOINT a; UPDATE staff_role_assignments SET ends_at=now() WHERE id_staff_role_assignment=1; INSERT INTO staff_role_assignments(id_staff_member,id_staff_role) VALUES (1,1); SET CONSTRAINTS ALL IMMEDIATE; SELECT 'role change same moment ok'; ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;

\echo
SAVEPOINT a; INSERT INTO token_purchases(id_client,id_currency,token_count) VALUES (1,'PLN',5); INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (10,'PLN',current_date,(SELECT max(id_token_purchase) FROM token_purchases)); INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (10,'PLN',current_date,(SELECT max(id_token_purchase) FROM token_purchases)); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO token_purchases(id_client,id_currency,token_count) VALUES (1,'PLN',5); INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (10,'PLN',current_date,(SELECT max(id_token_purchase) FROM token_purchases)); UPDATE payments SET status='failed' WHERE id_payment=(SELECT max(id_payment) FROM payments); INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (10,'PLN',current_date,(SELECT max(id_token_purchase) FROM token_purchases)); SELECT 'retry after failed ok'; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_subscription,period_starts_at) VALUES (100,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1)+interval '720 hours'),(100,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1)+interval '720 hours'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO clients DEFAULT VALUES; INSERT INTO companies(id_client,name,billing_data) VALUES (currval('clients_id_client_seq'),'NoMail','bd'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO clients DEFAULT VALUES; INSERT INTO companies(id_client,name,billing_data,email,phone_number) VALUES (currval('clients_id_client_seq'),'BadPhone','bd','d@x.pl','12-34'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO clients DEFAULT VALUES; INSERT INTO companies(id_client,name,billing_data,email) VALUES (currval('clients_id_client_seq'),'BadMail','bd','d x.pl'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO staff_payments(id_staff_member,amount,id_currency,paid_on,account_number) VALUES (1,100,'XXX',current_date,'\x00'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO staff_payments(id_staff_member,amount,id_currency,paid_on,account_number) VALUES (1,100,'PLN',current_date,'\x00'); SELECT 'staff payment ok'; ROLLBACK TO a;

\echo
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'14:00','15:00',current_date,extract(isodow from current_date+3)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations)));
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+3)+time '14:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '15:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations)));
INSERT INTO reservations(id_client) VALUES (2); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); SAVEPOINT b; INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+3)+time '14:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '15:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO b;
UPDATE single_reservations SET status='cancelled', cancelled_at=now() WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations);
INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+3)+time '14:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '15:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); SELECT 'freed slot booked ok';
SAVEPOINT b; INSERT INTO reservations(id_client) VALUES (2); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+10)+time '14:00') AT TIME ZONE 'Europe/Warsaw',((current_date+10)+time '15:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); ROLLBACK TO b;
ROLLBACK TO a;
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (200,'PLN',current_date,1); UPDATE payments SET status='paid', paid_on=current_date, provider_transaction_no='t9' WHERE id_payment=(SELECT max(id_payment) FROM payments); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'16:00','17:00',current_date,extract(isodow from current_date+3)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations)));
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,status,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+3)+time '16:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '17:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,'unpaid',(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations)));
UPDATE single_reservations SET status='cancelled', cancelled_at=now() WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations);
SELECT 'unpaid cancel', token_balance, (SELECT count(*) FROM token_balance_entries WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations)) FROM clients WHERE id_client=1; ROLLBACK TO a;

\echo
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'16:00','17:00',current_date,extract(isodow from current_date+3)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations)));
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,status,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+3)+time '16:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '17:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,'unpaid',(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations)));
UPDATE periodic_reservations SET status='payment_overdue' WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations);
UPDATE periodic_reservations SET status_changed_at=now()-interval '30 days', end_time='17:00' WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations);
SELECT 'changed at kept', status_changed_at=now() FROM periodic_reservations WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations);
SAVEPOINT b; UPDATE single_reservations SET status='expired' WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations); ROLLBACK TO b;
SET session_replication_role = replica; UPDATE periodic_reservations SET status_changed_at=now()-interval '15 days' WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations); SET session_replication_role = origin;
INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,status,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+10)+time '16:00') AT TIME ZONE 'Europe/Warsaw',((current_date+10)+time '17:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,'unpaid',(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations)));
UPDATE single_reservations SET status='expired' WHERE id_single_reservation=(SELECT max(id_single_reservation)-1 FROM single_reservations);
SELECT 'periodic ended', status, ends_on=current_date, (SELECT count(*) FROM single_reservations WHERE id_periodic_reservation=p.id_periodic_reservation AND status='expired') FROM periodic_reservations p WHERE id_periodic_reservation=(SELECT max(id_periodic_reservation) FROM periodic_reservations);
SELECT 'expired', token_balance, (SELECT count(*) FROM token_balance_entries WHERE id_single_reservation IN (SELECT id_single_reservation FROM single_reservations WHERE status='expired')) FROM clients WHERE id_client=1;
INSERT INTO reservations(id_client) VALUES (2); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+3)+time '16:00') AT TIME ZONE 'Europe/Warsaw',((current_date+3)+time '17:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); SELECT 'expired slot booked ok';
SAVEPOINT b; UPDATE single_reservations SET status='confirmed' WHERE status='expired'; ROLLBACK TO b;
INSERT INTO reservations(id_client) VALUES (2); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO single_reservations(id_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),((current_date+17)+time '16:00') AT TIME ZONE 'Europe/Warsaw',((current_date+17)+time '17:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations))); SELECT 'future weekly slot free ok';
ROLLBACK TO a;
\echo === GROUP 3
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_token_purchase) VALUES (199,'PLN',current_date,1); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_subscription,period_starts_at) VALUES (90,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1)+interval '720 hours'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_subscription,period_starts_at) VALUES (100,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1)+interval '744 hours'); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO payments(amount,id_currency,due_on,id_subscription,period_starts_at) VALUES (100,'PLN',current_date,1,(SELECT starts_at FROM subscriptions WHERE id_subscription=1)+interval '720 hours'); UPDATE payments SET status='failed' WHERE id_payment=(SELECT max(id_payment) FROM payments); SELECT 'failed ends', ends_at - starts_at, end_reason FROM subscriptions; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO token_balance_entries(id_token_purchase,token_change) VALUES (1,100); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO token_balance_entries(id_single_reservation,token_change) VALUES (1,-10); ROLLBACK TO a;
SAVEPOINT a; UPDATE token_purchases SET total=1; ROLLBACK TO a;
SAVEPOINT a; UPDATE subscription_periods SET price_charged=1; ROLLBACK TO a;
SAVEPOINT a; UPDATE payments SET amount=1 WHERE id_payment=1; ROLLBACK TO a;
SAVEPOINT a; DELETE FROM payments WHERE id_payment=1; ROLLBACK TO a;
SAVEPOINT a; UPDATE token_prices SET price=3; ROLLBACK TO a;
SAVEPOINT a; INSERT INTO token_prices(id_currency,price,valid_from) VALUES ('PLN',3,current_date+10); DELETE FROM token_prices WHERE valid_from=current_date+10; \echo future price delete ok
ROLLBACK TO a;
SAVEPOINT a; UPDATE currencies SET retired_on=current_date; INSERT INTO token_purchases(id_client,id_currency,token_count,unit_price,total) VALUES (1,'PLN',1,0,0); ROLLBACK TO a;
SAVEPOINT a; INSERT INTO invoices(id_client,invoice_number,billing_data_copy) VALUES (2,'F1','bd'); INSERT INTO invoice_items(id_invoice,id_payment) VALUES (1,1); ROLLBACK TO a;
SAVEPOINT a; UPDATE token_balance_entries SET token_change=5; ROLLBACK TO a;
SAVEPOINT a; DELETE FROM change_history_entries; ROLLBACK TO a;
SAVEPOINT a; DELETE FROM membership_roles; ROLLBACK TO a;
\echo
SAVEPOINT a; INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO reservations(id_client) VALUES (1); INSERT INTO _rs VALUES (currval(pg_get_serial_sequence('public.reservations','id_reservation')),2); INSERT INTO periodic_reservations(id_reservation,start_time,end_time,starts_on,weekday,id_space) VALUES ((SELECT max(id_reservation)-1 FROM reservations),'09:00','10:00',current_date,extract(isodow from current_date+2)::int,(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation)-1 FROM reservations)));
INSERT INTO single_reservations(id_reservation,id_periodic_reservation,starts_at,ends_at,token_cost,allowance_part,bought_part,status,id_space) VALUES ((SELECT max(id_reservation) FROM reservations),(SELECT max(id_periodic_reservation) FROM periodic_reservations),((current_date+2)+time '09:00') AT TIME ZONE 'Europe/Warsaw',((current_date+2)+time '10:00') AT TIME ZONE 'Europe/Warsaw',0,0,0,'unpaid',(SELECT id_space FROM _rs WHERE id_reservation = (SELECT max(id_reservation) FROM reservations)));
UPDATE periodic_reservations SET status='payment_overdue';
UPDATE single_reservations SET status='confirmed' WHERE id_single_reservation=(SELECT max(id_single_reservation) FROM single_reservations);
SELECT 'overdue cleared', status FROM periodic_reservations; ROLLBACK TO a;
SELECT 'history rows', count(*), count(*) FILTER (WHERE id_staff_member=1), count(DISTINCT changed_table) FROM change_history_entries;
\set ON_ERROR_STOP 1
SET CONSTRAINTS ALL IMMEDIATE;
\echo === ALL DONE
ROLLBACK;
