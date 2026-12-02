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
\echo #REFUSE editing a valid space token cost
SAVEPOINT a; UPDATE space_token_costs SET tokens_per_minute=5 WHERE id_space=1; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE deleting a valid space token cost
SAVEPOINT a; DELETE FROM space_token_costs WHERE id_space=2; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE editing a valid tier allowance
SAVEPOINT a; INSERT INTO tier_allowances(id_tier,tokens,valid_from) VALUES (1,600,'2025-06-01'); UPDATE tier_allowances SET tokens=1 WHERE valid_from='2025-06-01'; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE editing valid opening hours
SAVEPOINT a; UPDATE opening_hours SET closes_at='12:00' WHERE weekday=1; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #REFUSE deleting valid opening hours
SAVEPOINT a; DELETE FROM opening_hours WHERE weekday=1; SELECT 'NOT REFUSED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT a future token cost changed and removed
SAVEPOINT a; INSERT INTO space_token_costs VALUES (1,2,current_date+10); UPDATE space_token_costs SET tokens_per_minute=3 WHERE valid_from=current_date+10; DELETE FROM space_token_costs WHERE valid_from=current_date+10; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT new opening hours from a later date
SAVEPOINT a; INSERT INTO opening_hours(id_building,weekday,opens_at,closes_at,valid_from) VALUES (1,1,'09:00','17:00',current_date+7); UPDATE opening_hours SET closes_at='18:00' WHERE valid_from=current_date+7; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
\echo #ACCEPT a future tier allowance changed
SAVEPOINT a; INSERT INTO tier_allowances(id_tier,tokens,valid_from) VALUES (1,700,current_date+5); UPDATE tier_allowances SET tokens=800 WHERE valid_from=current_date+5; SELECT 'ACCEPTED';
ROLLBACK TO a; SET CONSTRAINTS ALL DEFERRED;
ROLLBACK;
