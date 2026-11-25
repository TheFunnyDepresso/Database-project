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
\echo ### remaining procedures
\echo #ACCEPT change_building with a new time zone, no bookings yet
CALL change_building(:S1, 2, 'B2 new', 'A2 new', 'desc', 'Europe/London');
SELECT 'building', name, time_zone FROM buildings WHERE id_building = 2;
CALL buy_tokens(:A, NULL, 'PLN', 100) \gset tk_
CALL record_payment_result(:tk_p_id_payment, true, 'tk1');
CALL book_single(:A, NULL, 4, pg_temp.t(2,10,'Europe/London'), pg_temp.t(2,11,'Europe/London'));
SELECT 'booked', count(*) FROM single_reservations;
\echo #REFUSE time zone change while a booking exists
CALL change_building(:S1, 2, 'B2 new', 'A2 new', 'desc', 'Europe/Warsaw');
\echo #ACCEPT change_password keeps this session, ends the others
CALL log_in('anna','secret123',NULL) \gset a2_
CALL change_password(:A, 'secret123', 'newsecret9');
SELECT 'sessions left', count(*) FROM user_sessions s JOIN user_accounts u USING (id_user_account) WHERE u.username='anna' AND s.revoked_at IS NULL;
\echo #REFUSE wrong old password, the other session
CALL change_password(:A, 'secret123', 'another99');
CALL change_profile(:'a2_p_token', 'A', '+48 1');
\echo #ACCEPT remove a group member
CALL create_user_group(:C, :CO, 'G', NULL) \gset g_
CALL add_group_member(:C, :g_p_id_user_group, pg_temp.u('cara'));
SELECT max(id_group_membership) AS gm FROM group_memberships \gset
CALL remove_group_member(:C, :gm);
SELECT 'group', ends_on IS NOT NULL FROM group_memberships;
\echo #ACCEPT retire a tier from tomorrow
CALL retire_tier(:S1, 2, current_date + 1);
SELECT 'tier', retired_on = current_date + 1 FROM tiers WHERE id_tier = 2;
\echo #REFUSE retire a tier in the past
CALL retire_tier(:S1, 1, current_date - 1);
