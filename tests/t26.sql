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
('price.manage',false),('tier.manage',false),('currency.manage',false),('staff.manage',false),('staff.pay',false),('client.block',false),('company_owner.reassign',false),('settings.manage',false),('layout.manage',true),('layout.manage_any',false),('staff_role.manage',false),('company_role.manage',false),('history.view',false);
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
CALL save_payment_method(:A, NULL, 'pm_a', '1111') \gset pma_
CALL start_subscription(:A, NULL, 1, 'PLN', :pma_p_id_payment_method) \gset sa_
CALL record_payment_result(:sa_p_id_payment, true, 'a1');
\echo ### public catalog
SELECT * FROM list_buildings();
SELECT id_floor, floor_number, id_room, room_number, id_space, space_name, space_type, tokens_per_minute FROM building_layout(1);
SELECT * FROM list_space_types();
SELECT count(*) AS weekdays FROM opening_hours_of(1);
SELECT * FROM list_tiers();
SELECT * FROM list_currencies();
SELECT * FROM list_company_roles();
\echo ### set up company data
CALL buy_tokens(:A, NULL, 'PLN', 500) \gset bt_
CALL record_payment_result(:bt_p_id_payment, true, 'tok1');
CALL create_company(:A, 'Acme', 'Acme billing', 'acme@x.pl', NULL) \gset co_
CALL invite_member(:A, :co_p_id_company, 'bartek@x.pl', 1) \gset inv_
SELECT id_invitation, company_name, role, sender_username FROM my_invitations(:B);
SELECT id_invitation, recipient_username, status FROM company_invitations(:A, :co_p_id_company);
CALL answer_invitation(:B, :inv_p_id_invitation, true);
SELECT name, role FROM my_companies(:B);
CALL create_user_group(:A, :co_p_id_company, 'team') \gset g_
CALL add_group_member(:A, :g_p_id_user_group, pg_temp.u('bartek'));
SELECT group_name, username FROM company_groups(:B, :co_p_id_company);
CALL book_single(:A, NULL, 1, pg_temp.t(3,10), pg_temp.t(3,12)) \gset bk_
SELECT id_single_reservation, id_reservation IS NOT NULL AS has_res, status FROM my_reservations(:A);
CALL grant_access(:A, pg_temp.res(:bk_p_id_single_reservation), pg_temp.u('cara'), NULL, pg_temp.t(3,10), pg_temp.t(3,11)) \gset ga_
SELECT receiver_username, from_request FROM reservation_access(:A, pg_temp.res(:bk_p_id_single_reservation));
SELECT space_name, building_name FROM my_access(:C);
CALL request_reservation(:B, :co_p_id_company, 2, pg_temp.t(4,10), pg_temp.t(4,11)) \gset rq_
SELECT kind, space_name, status FROM my_requests(:B);
SELECT kind, asker_username, status FROM company_requests(:A, :co_p_id_company);
\echo ### personal reads
SELECT username, status, token_balance FROM my_profile(:A);
SELECT tier, allowance_left IS NOT NULL AS has_period FROM my_subscriptions(:A);
SELECT pays_for, status, token_count FROM my_payments(:A);
SELECT provider_reference, card_last4 FROM my_payment_methods(:A);
SELECT count(*) AS periodics FROM my_periodic_reservations(:A);
CALL issue_invoice(:S1, pg_temp.cl('anna'), 'INV-1', ARRAY[:bt_p_id_payment]::bigint[]) \gset iv_
SELECT invoice_number, amount FROM my_invoices(:A);
\echo ### staff reads
SELECT name, role FROM staff_profile(:S1);
SELECT count(*) AS staff_rows FROM list_staff(:S1);
SELECT name, all_permissions @> '{history.view}' AS admin_all FROM list_staff_roles(:S1) WHERE name = 'system admin';
SELECT count(*) > 20 AS many FROM list_staff_permissions(:S2);
SELECT count(*) AS company_permissions FROM list_company_permissions(:S2);
SELECT count(*) > 5 AS has_settings FROM list_settings(:S2);
CALL set_tier_price(:S1, 1, 'PLN', 120, current_date + 10);
CALL add_closed_day(:S1, 1, current_date + 20, 'holiday');
SELECT kind, value FROM planned_changes(:S2);
SELECT * FROM closed_days_of(1);
CALL mark_out_of_order(:S1, 3, pg_temp.t(5,0), NULL, 'broken') \gset oo_
SELECT space_name, reason FROM out_of_order_spaces(1);
SELECT kind, name FROM find_clients(:S1, 'ac');
SELECT pays_for, id_invoice IS NOT NULL AS invoiced FROM client_payments(:S1, pg_temp.cl('anna'));
SELECT username, role, account_status FROM staff_company_members(:S1, :co_p_id_company);
SELECT client_name, space_name, status FROM building_reservations(:S1, 1, now(), now() + interval '30 days');
SELECT count(*) AS entries FROM entry_log(:M, 1, now() - interval '1 day', now());
SELECT changed_table, old_value ? 'password_hash' AS old_hash, new_value ? 'password_hash' AS new_hash FROM change_history_of(:S1, 'user_accounts', jsonb_build_object('id_user_account', pg_temp.u('anna')), 3);
SELECT count(*) AS payments FROM list_staff_payments(:S1, 2);
\echo ### follow-ups
SELECT receiver_username, reservation_status, usable FROM reservation_access(:A, pg_temp.res(:bk_p_id_single_reservation));
CALL cancel_single(:A, :bk_p_id_single_reservation, 'plans changed');
SELECT receiver_username, reservation_status, usable FROM reservation_access(:A, pg_temp.res(:bk_p_id_single_reservation));
SELECT count(*) AS grants_left FROM my_access(:C);
CALL set_opening_hours(:S1, 1, extract(isodow FROM current_date + 30)::int, '09:00', '17:00', current_date + 30);
SELECT opens_at, closes_at FROM opening_hours_of(1) WHERE weekday = extract(isodow FROM current_date + 30);
SELECT opens_at, closes_at FROM opening_hours_of(1, current_date + 30) WHERE weekday = extract(isodow FROM current_date + 30);
SELECT building_today(1) BETWEEN current_date - 1 AND current_date + 1 AS local_today;
CALL change_staff_member(:S1, 2, 'Desk', 'desk@x.pl', NULL, '\x00', 'secret pay');
SELECT new_value ? 'payroll_info' AS shows_payroll FROM change_history_of(:S1, 'staff_members', '{"id_staff_member": 2}', 1);
\echo ### refusals
\echo #REFUSE company invitations without member.invite
SELECT * FROM company_invitations(:B, :co_p_id_company);
\echo #REFUSE company requests without request.decide
SELECT * FROM company_requests(:B, :co_p_id_company);
\echo #REFUSE groups of a company the user isn't in
SELECT * FROM company_groups(:C, :co_p_id_company);
\echo #REFUSE access list of someone else's reservation
SELECT * FROM reservation_access(:C, pg_temp.res(:bk_p_id_single_reservation));
\echo #REFUSE company payments without balance.view
SELECT * FROM my_payments(:B, :co_p_id_company);
\echo #REFUSE company subscriptions without subscription.manage
SELECT * FROM my_subscriptions(:B, :co_p_id_company);
\echo #REFUSE staff list without staff.manage
SELECT * FROM list_staff(:S2);
\echo #REFUSE client search without a client permission
SELECT * FROM find_clients(:S2, 'a');
\echo #REFUSE building reservations without reservation.cancel there
SELECT * FROM building_reservations(:S2, 1, now(), now() + interval '1 day');
\echo #REFUSE entry log without building.manage there
SELECT * FROM entry_log(:M, 2, now() - interval '1 day', now());
\echo #REFUSE history without history.view
SELECT * FROM change_history_of(:M, 'user_accounts');
\echo #REFUSE staff read with a user token
SELECT * FROM list_settings(:A);
\echo #REFUSE user read with a staff token
SELECT * FROM my_profile(:S1);
\echo #REFUSE bad token
SELECT * FROM my_companies('nope');
