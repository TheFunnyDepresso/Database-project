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
\echo ### history of deletes and role tables
INSERT INTO closed_days(id_building,closed_on,reason) VALUES (1,'2027-03-01','test');
DELETE FROM closed_days WHERE id_building=1 AND closed_on='2027-03-01';
UPDATE company_roles SET name='employee' WHERE id_company_role=1;
DELETE FROM staff_role_permissions WHERE id_staff_role=3 AND id_staff_permission=(SELECT id_staff_permission FROM staff_permissions WHERE code='space.manage');
SELECT changed_table, changed_record_key, old_value IS NOT NULL AS has_old, new_value IS NOT NULL AS has_new, id_staff_member
FROM change_history_entries WHERE changed_table IN ('closed_days','company_roles','staff_role_permissions','staff_roles','company_role_permissions','tier_allowances','space_token_costs')
ORDER BY id_change_history_entry DESC LIMIT 6;
SELECT changed_table, count(*) FROM change_history_entries GROUP BY 1 ORDER BY 1;
\echo ### schema version
SELECT schema_version();
SELECT proconfig FROM pg_proc WHERE proname='raise_rule';
ROLLBACK;
