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

CALL create_company(:B,'Comp','Comp sp. z o.o.','comp@x.pl',NULL) \gset co_
\set CO :co_p_id_company
CALL invite_member(:B, :CO, 'cara@x.pl', company_role('manager')) \gset i2_
CALL answer_invitation(:C, :i2_p_id_invitation, true);
CALL invite_member(:B, :CO, 'dan@x.pl', company_role('employee')) \gset i3_
CALL answer_invitation(:D, :i3_p_id_invitation, true);
CALL buy_tokens(:B, :CO, 'PLN', 1000) \gset p1_
CALL record_payment_result(:p1_p_id_payment, true, 'tx1');
CALL save_payment_method(:B, :CO, 'pm_co', '4242') \gset pm_
CALL start_subscription(:B, :CO, 1, 'PLN', :pm_p_id_payment_method) \gset sp_
CALL record_payment_result(:sp_p_id_payment, true, 'tx2');

\echo ### 1 repeats of a removed member
\echo #ACCEPT cara makes a company periodic, is removed, and later repeats are still created
CALL create_periodic(:C, :CO, 2, 3, '10:00', '11:00', current_date, NULL) \gset cp_
CALL remove_member(:B, current_membership(pg_temp.u('cara'), :CO));
SELECT 'more repeats', create_repeats(:cp_p_id_periodic_reservation, now() + interval '60 days') > 0;
CALL change_tier(:B, :CO, 2) \gset ct_
CALL record_payment_result(:ct_p_id_payment, true, 'tx3');
SELECT 'payment', status FROM payments WHERE id_payment = :ct_p_id_payment;
\echo #REFUSE removed cara books for the company
CALL book_single(:C, :CO, 1, pg_temp.t(2,10), pg_temp.t(2,11));
\echo #REFUSE changing the booking path of a reservation
UPDATE reservations SET id_made_by_membership = current_membership(pg_temp.u('bartek'), :CO) WHERE id_made_by_membership IS NOT NULL;

\echo ### 2 removed member at the door
CALL book_single(:B, :CO, 4, date_trunc('hour', now()) + interval '2 hours', date_trunc('hour', now()) + interval '3 hours') \gset bb_
CALL request_reservation(:D, :CO, 4, date_trunc('hour', now()) + interval '4 hours', date_trunc('hour', now()) + interval '5 hours') \gset rq_
CALL decide_request(:B, :rq_p_id_request, true) \gset dq_
SET session_replication_role = replica;
UPDATE single_reservations SET starts_at = date_trunc('hour', now()), ends_at = date_trunc('hour', now()) + interval '1 hour' WHERE id_single_reservation = :dq_p_id_created;
SET session_replication_role = origin;
CALL issue_access_token(:D) \gset dat_
\echo #ACCEPT dan enters the booking he asked for
CALL log_entry(:'dat_p_access_token', 4, 'in');
CALL log_entry(:'dat_p_access_token', 4, 'out');
CALL remove_member(:B, current_membership(pg_temp.u('dan'), :CO));
\echo #REFUSE removed dan enters it
CALL log_entry(:'dat_p_access_token', 4, 'in');

\echo ### 3 future end of a periodic
CALL buy_tokens(:E, NULL, 'PLN', 240) \gset ebt_
CALL record_payment_result(:ebt_p_id_payment, true, 'ebt');
CALL create_periodic(:E, NULL, 3, 6, '10:00', '11:00', current_date, NULL) \gset ep_
\echo #ACCEPT end 60 days ahead keeps it active and repeats keep coming
CALL end_periodic(:E, :ep_p_id_periodic_reservation, current_date + 60);
SELECT 'future end', status, ends_on = current_date + 60, create_repeats(id_periodic_reservation, now() + interval '90 days') FROM periodic_reservations WHERE id_periodic_reservation = :ep_p_id_periodic_reservation;
SELECT 'last repeat before end', max(starts_at)::date <= current_date + 60 FROM single_reservations WHERE id_periodic_reservation = :ep_p_id_periodic_reservation;

\echo ### 4 blocking locks and cascade
\echo #ACCEPT block bartek blocks Comp too, in one call
CALL block_client(:S1, pg_temp.cl('bartek'), 'spam');
SELECT 'blocked', (SELECT status FROM user_accounts WHERE username = 'bartek'), (SELECT status FROM companies WHERE id_company = :CO), (SELECT count(*) FROM block_records);

\echo ### 7 and 8 balance and unpaid payments
CALL buy_tokens(:A, NULL, 'PLN', 10) \gset up_
SET session_replication_role = replica;
UPDATE payments SET due_on = current_date - 3 WHERE id_payment = :up_p_id_payment;
SET session_replication_role = origin;
\echo #ACCEPT anna sees her own balance and unpaid payment
SELECT 'own balance', token_balance FROM my_balance(:A);
SELECT 'own unpaid', count(*), min(pays_for) FROM my_unpaid_payments(:A);
\echo #ACCEPT staff with invoice.issue lists them
SELECT 'staff unpaid', count(*) FROM client_unpaid_payments(:S1, pg_temp.cl('anna'));
\echo #REFUSE desk staff lists them
SELECT * FROM client_unpaid_payments(:S2, pg_temp.cl('anna'));
CALL create_company(:A,'Comp2','Comp2 sp. z o.o.','comp2@x.pl',NULL) \gset co2_
CALL invite_member(:A, :co2_p_id_company, 'eve@x.pl', company_role('employee')) \gset i4_
CALL answer_invitation(:E, :i4_p_id_invitation, true);
\echo #REFUSE employee eve reads the company balance or unpaid payments
SELECT * FROM my_balance(:E, :co2_p_id_company);
SELECT * FROM my_unpaid_payments(:E, :co2_p_id_company);
\echo #ACCEPT owner anna reads them
SELECT 'company balance', token_balance FROM my_balance(:A, :co2_p_id_company);

\echo ### 10 edit procedures
\echo #ACCEPT company and group edits by the owner
CALL change_company(:A, :co2_p_id_company, 'Comp Two', 'Comp Two SA', 'two@x.pl', '+48 9');
CALL create_user_group(:A, :co2_p_id_company, 'G', NULL) \gset g_
CALL rename_user_group(:A, :g_p_id_user_group, 'Team');
SELECT 'company', name, email, (SELECT name FROM user_groups WHERE id_user_group = :g_p_id_user_group) FROM companies WHERE id_company = :co2_p_id_company;
\echo #REFUSE employee eve edits the company
CALL change_company(:E, :co2_p_id_company, 'X', 'X', 'x@x.pl', NULL);
\echo #ACCEPT payment method change
CALL save_payment_method(:A, NULL, 'pm_a2', '1111') \gset pm2_
CALL save_payment_method(:A, NULL, 'pm_a1', '0000') \gset pm1_
CALL start_subscription(:A, NULL, 1, 'PLN', :pm1_p_id_payment_method) \gset asp_
CALL record_payment_result(:asp_p_id_payment, true, 'tx9');
CALL change_payment_method(:A, NULL, :pm2_p_id_payment_method);
SELECT 'method', id_payment_method = :pm2_p_id_payment_method FROM subscriptions WHERE id_subscription = current_subscription(pg_temp.cl('anna'));
\echo #REFUSE a payment method of another client
CALL change_payment_method(:A, NULL, :pm_p_id_payment_method);
\echo #ACCEPT places and layout
CALL change_floor(:M, 1, 5);
CALL change_room(:M, 1, '1A');
CALL set_layout(:S1, 'floor', 1, 10, 20, 'https://x/floor0.svg');
CALL set_layout(:S1, 'room', 1, 3, 4, 'https://x/floor0.svg');
CALL set_layout(:S1, 'space', 1, 1.5, 2.5);
SELECT 'layout', (SELECT floor_number FROM floors WHERE id_floor = 1), (SELECT room_number FROM rooms WHERE id_room = 1), (SELECT count(*) FROM outlines), (SELECT center_x FROM spaces WHERE id_space = 1);
\echo #REFUSE manager without layout.manage, an outline on a space
CALL set_layout(:M, 'floor', 1, 1, 1);
CALL set_layout(:S1, 'space', 1, 1, 1, 'https://x/s.svg');
\echo #ACCEPT space type edit, planned values corrected and removed
CALL change_space_type(:S1, 1, 'hot desk', 'any free desk');
CALL set_token_price(:S1, 'PLN', 3, current_date + 10);
CALL set_token_price(:S1, 'PLN', 4, current_date + 10);
SELECT 'corrected', price FROM token_prices WHERE valid_from = current_date + 10;
CALL remove_planned_token_price(:S1, 'PLN', current_date + 10);
CALL set_space_token_cost(:S1, 1, 3, current_date + 10);
CALL remove_planned_space_token_cost(:S1, 1, current_date + 10);
CALL set_tier_price(:S1, 1, 'PLN', 150, current_date + 10);
CALL remove_planned_tier_price(:S1, 1, 'PLN', current_date + 10);
CALL set_tier_allowance(:S1, 1, 900, current_date + 10);
CALL remove_planned_tier_allowance(:S1, 1, current_date + 10);
CALL set_opening_hours(:M, 1, 1, '09:00', '18:00', current_date + 10);
CALL remove_planned_opening_hours(:M, 1, 1, current_date + 10);
CALL add_closed_day(:M, 1, current_date + 10, 'party');
CALL remove_closed_day(:M, 1, current_date + 10);
SELECT 'planned left', (SELECT count(*) FROM token_prices WHERE valid_from > current_date) + (SELECT count(*) FROM space_token_costs WHERE valid_from > current_date) + (SELECT count(*) FROM tier_prices WHERE valid_from > current_date) + (SELECT count(*) FROM closed_days);
\echo #REFUSE correcting or removing a value already valid
CALL set_token_price(:S1, 'PLN', 5, '2026-01-01');
CALL remove_planned_token_price(:S1, 'PLN', '2026-01-01');
CALL remove_planned_tier_price(:S1, 1, 'PLN', current_date + 11);
\echo #ACCEPT tier rename and move
CALL change_tier_details(:S1, 2, 'Pro', 1);
SELECT 'tiers', string_agg(name || ':' || position, ',' ORDER BY position) FROM tiers;
\echo #REFUSE a tier position out of range
CALL change_tier_details(:S1, 2, 'Pro', 9);
\echo #ACCEPT staff edits
CALL change_staff_member(:S1, 2, 'Desk Two', 'desk2@x.pl', 'room 1', '\x02', 'monthly');
CALL change_staff_password(:S2, 'deskpass1', 'deskpass22');
CALL staff_log_in('desk2@x.pl', 'deskpass22', NULL);
\echo #REFUSE old staff password, desk staff edits staff
CALL change_staff_password(:S1, 'wrongpass', 'whatever12');
CALL change_staff_member(:M, 2, 'X', 'x@x.pl', NULL, '\x02', NULL);
\echo #ACCEPT staff and company roles
CALL add_staff_role(:S1, 'cleaner', NULL, NULL) \gset sr_
CALL set_staff_role_permission(:S1, :sr_p_id_staff_role, 'space.enter', true);
CALL change_staff_role(:S1, :sr_p_id_staff_role, 'cleaning', NULL);
CALL set_staff_role_permission(:S1, :sr_p_id_staff_role, 'space.enter', false);
CALL add_company_role(:S1, 'assistant', 1, NULL) \gset cr_
CALL set_company_role_permission(:S1, :cr_p_id_company_role, 'group.manage', true);
CALL change_company_role(:S1, 2, 'lead', 1);
SELECT 'roles', (SELECT name FROM staff_roles WHERE id_staff_role = :sr_p_id_staff_role), (SELECT count(*) FROM staff_role_permissions WHERE id_staff_role = :sr_p_id_staff_role), (SELECT count(*) FROM company_role_permissions WHERE id_company_role = :cr_p_id_company_role), (SELECT name FROM company_roles WHERE id_company_role = 2);
\echo #REFUSE renaming owner or system admin, an unknown code, a role cycle, desk staff
CALL change_company_role(:S1, 3, 'boss', 2);
CALL change_staff_role(:S1, 1, 'root', NULL);
CALL set_staff_role_permission(:S1, :sr_p_id_staff_role, 'nope', true);
CALL change_company_role(:S1, 1, 'employee', 3);
CALL add_staff_role(:M, 'x', NULL, NULL);

\echo ### 6 system admin keeps every permission
\echo #ACCEPT a new permission goes to system admin at once
INSERT INTO staff_permissions (code, is_building_level) VALUES ('report.view', false);
SELECT 'admin has it', staff_has_permission(1, 'report.view');
\echo #REFUSE taking a permission from system admin, by procedure or directly
CALL set_staff_role_permission(:S1, 1, 'report.view', false);
DELETE FROM staff_role_permissions WHERE id_staff_role = 1 AND id_staff_permission = (SELECT id_staff_permission FROM staff_permissions WHERE code = 'report.view');
\echo #ACCEPT a permission removed as a correction takes its admin row with it
BEGIN;
DELETE FROM staff_role_permissions WHERE id_staff_permission = (SELECT id_staff_permission FROM staff_permissions WHERE code = 'report.view');
DELETE FROM staff_permissions WHERE code = 'report.view';
COMMIT;
SELECT 'gone', count(*) FROM staff_permissions WHERE code = 'report.view';
