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
CALL buy_tokens(:B, :CO, 'PLN', 500) \gset p1_
CALL record_payment_result(:p1_p_id_payment, true, 'tx1');
CALL buy_tokens(:B, NULL, 'PLN', 100) \gset p2_
CALL record_payment_result(:p2_p_id_payment, true, 'tx2');
CALL save_payment_method(:A, NULL, 'pm_anna', '4242') \gset pm_
CALL start_subscription(:A, NULL, 1, 'PLN', :pm_p_id_payment_method) \gset sp1_
CALL record_payment_result(:sp1_p_id_payment, true, 'tx3');
CALL buy_tokens(:A, NULL, 'PLN', 300) \gset tp1_
CALL record_payment_result(:tp1_p_id_payment, true, 'tx4');
SELECT 'start', pg_temp.left_('anna'), pg_temp.bal('anna'), pg_temp.bal('bartek'), pg_temp.bal('Comp');

\echo ### places
\echo #ACCEPT admin adds a building
CALL add_building(:S1, 'B3', 'A3', 'Europe/Warsaw', NULL) \gset b3_
\echo #REFUSE manager adds a building
CALL add_building(:M, 'B4', 'A4', 'Europe/Warsaw', NULL);
\echo #REFUSE a made-up time zone
CALL add_building(:S1, 'B5', 'A5', 'Mars/Olympus', NULL);
\echo #ACCEPT manager adds a floor, room and space in B1
CALL add_floor(:M, 1, 1) \gset f_
CALL add_room(:M, :f_p_id_floor, '101') \gset r_
CALL add_space(:M, :r_p_id_room, 1, 'S5', 4, 2) \gset sp_
SELECT 'new space', token_cost(:sp_p_id_space, pg_temp.t(1,10), pg_temp.t(1,11));
\echo #REFUSE manager adds a floor in B3
CALL add_floor(:M, :b3_p_id_building, 1);
\echo #REFUSE manager adds a space type
CALL add_space_type(:M, 'booth', NULL);
\echo #ACCEPT admin adds and retires a space type
CALL add_space_type(:S1, 'booth', NULL) \gset st_
CALL retire_space_type(:S1, :st_p_id_space_type, current_date);
\echo #REFUSE a space of a retired type
CALL add_space(:M, :r_p_id_room, :st_p_id_space_type, 'S6', 1, 1);
\echo #ACCEPT manager renames a space
CALL change_space(:M, :sp_p_id_space, 'S5 big', 6, 'window');
SELECT 'renamed', name, capacity FROM spaces WHERE id_space = :sp_p_id_space;

\echo ### closures cancel bookings with full return
CALL book_single(:A, NULL, 1, pg_temp.t(1,10), pg_temp.t(1,12)) \gset k1_
CALL book_single(:A, NULL, 2, pg_temp.t(1,18), pg_temp.t(1,20)) \gset k2_
CALL book_single(:A, NULL, 3, pg_temp.t(2,10), pg_temp.t(2,12)) \gset k3_
CALL book_single(:A, NULL, 4, pg_temp.t(3,10,'UTC'), pg_temp.t(3,12,'UTC')) \gset k4_
CALL create_periodic(:A, NULL, 1, extract(isodow FROM current_date + 1)::int, '18:00', '19:00', current_date, NULL) \gset kp_
SELECT 'booked', pg_temp.left_('anna'), pg_temp.bal('anna'), (SELECT count(*) FROM single_reservations WHERE id_periodic_reservation = :kp_p_id_periodic_reservation);
\echo #REFUSE opening hours from yesterday
CALL set_opening_hours(:M, 1, extract(isodow FROM current_date + 1)::int, '08:00', '17:00', current_date - 1);
\echo #ACCEPT manager shortens the weekday of tomorrow to 8-17
CALL set_opening_hours(:M, 1, extract(isodow FROM current_date + 1)::int, '08:00', '17:00', current_date);
SELECT 'hours', id_single_reservation = :k2_p_id_single_reservation OR id_periodic_reservation IS NOT NULL, status, cancel_reason, id_cancelled_by_staff_member FROM single_reservations WHERE status = 'cancelled' ORDER BY 1;
SELECT 'periodic', status, ends_on FROM periodic_reservations WHERE id_periodic_reservation = :kp_p_id_periodic_reservation;
\echo #ACCEPT closed day cancels the S3 booking
CALL add_closed_day(:M, 1, current_date + 2, 'holiday');
SELECT 'closed', status, cancel_reason FROM single_reservations WHERE id_single_reservation = :k3_p_id_single_reservation;
\echo #ACCEPT out of order cancels the S1 booking, then ends
CALL mark_out_of_order(:M, 1, pg_temp.t(1,9), pg_temp.t(1,11), 'leak') \gset oo_
SELECT 'out of order', status, cancel_reason FROM single_reservations WHERE id_single_reservation = :k1_p_id_single_reservation;
CALL end_out_of_order(:M, :oo_p_id_out_of_order_period, pg_temp.t(1,10));
SELECT 'ends', ends_at = pg_temp.t(1,10) FROM out_of_order_periods;
\echo #REFUSE ending it now, before it starts
CALL end_out_of_order(:M, :oo_p_id_out_of_order_period);
\echo #REFUSE retire in the past, and a bad kind
CALL retire_place(:S1, 'space', 4, current_date - 1);
CALL retire_place(:S1, 'garage', 4, current_date + 3);
\echo #REFUSE manager retires a space in B2
CALL retire_place(:M, 'space', 4, current_date + 3);
\echo #ACCEPT admin retires S4 from day 3
CALL retire_place(:S1, 'space', 4, current_date + 3);
SELECT 'retired', status, cancel_reason FROM single_reservations WHERE id_single_reservation = :k4_p_id_single_reservation;
SELECT 'all back', pg_temp.left_('anna'), pg_temp.bal('anna');

\echo ### prices
\echo #ACCEPT admin prices
CALL set_space_token_cost(:S1, 1, 2, current_date + 1);
CALL set_tier_price(:S1, 1, 'PLN', 120, current_date + 1);
CALL set_token_price(:S1, 'PLN', 3, current_date + 1);
CALL set_tier_allowance(:S1, 1, 700, current_date + 1);
SELECT 'cost is the rate on the booking day', token_cost(1, pg_temp.t(2,10), pg_temp.t(2,11)), token_cost(1, pg_temp.t(0,10), pg_temp.t(0,11));
\echo #REFUSE a price from yesterday
CALL set_token_price(:S1, 'PLN', 3, current_date - 1);
\echo #REFUSE manager sets an allowance, or a space price
CALL set_tier_allowance(:M, 1, 800, current_date + 1);
CALL set_space_token_cost(:M, 1, 3, current_date + 2);
\echo #ACCEPT a new tier at position 2
CALL add_tier(:S1, 'Business', 2, 2000, '{"PLN": 300}') \gset tier_
SELECT 'tiers', string_agg(name || ':' || position, ',' ORDER BY position) FROM tiers;
\echo #REFUSE a tier without a PLN price
CALL add_tier(:S1, 'Huge', 5, 9000, '{}');
\echo #ACCEPT EUR with every price
CALL add_currency(:S1, 'EUR', 0.5, '{"1": 25, "2": 50, "3": 75}');
\echo #REFUSE USD missing a tier price
CALL add_currency(:S1, 'USD', 0.6, '{"1": 30}');
\echo #ACCEPT retire EUR from tomorrow
CALL retire_currency(:S1, 'EUR', current_date + 1);
SELECT 'currencies', string_agg(id_currency || coalesce(':' || retired_on::text, ''), ',' ORDER BY id_currency) FROM currencies;

\echo ### staff
\echo #REFUSE a short password
CALL add_staff_member(:S1, 'New', 'new@x.pl', NULL, '\x01', 'short', current_date);
\echo #REFUSE manager adds staff
CALL add_staff_member(:M, 'New', 'new@x.pl', NULL, '\x01', 'newpass12', current_date);
\echo #ACCEPT admin adds staff, a role, a payment
CALL add_staff_member(:S1, 'New', 'new@x.pl', NULL, '\x01', 'newpass12', current_date) \gset ns_
CALL assign_staff_role(:S1, :ns_p_id_staff_member, 3, 1, NULL) \gset na_
CALL staff_log_in('new@x.pl','newpass12',NULL) \gset s4_
CALL add_closed_day(:'s4_p_token', 1, current_date + 5, 'works');
CALL add_staff_payment(:S1, :ns_p_id_staff_member, 4000, 'PLN', current_date) \gset pay_
SELECT 'staff pay', amount, account_number FROM staff_payments WHERE id_staff_payment = :pay_p_id_staff_payment;
\echo #REFUSE desk pays staff
CALL add_staff_payment(:S2, :ns_p_id_staff_member, 4000, 'PLN', current_date);
\echo #ACCEPT end the role; the new staff loses building rights
CALL end_staff_role(:S1, :na_p_id_staff_role_assignment);
\echo #REFUSE after the role ended
CALL add_closed_day(:'s4_p_token', 1, current_date + 6, 'works');
\echo #REFUSE ending the role twice
CALL end_staff_role(:S1, :na_p_id_staff_role_assignment);
\echo #REFUSE ending the only system admin
CALL end_staff_role(:S1, 1);
\echo #ACCEPT end employment today
CALL end_employment(:S1, :ns_p_id_staff_member, current_date);
SELECT 'employment', employed_until = current_date FROM staff_members WHERE id_staff_member = :ns_p_id_staff_member;

\echo ### blocking
CALL book_single(:B, NULL, 1, pg_temp.t(4,13), pg_temp.t(4,14)) \gset bb_
CALL book_single(:C, :CO, 2, pg_temp.t(4,13), pg_temp.t(4,15)) \gset cb_
SELECT 'before block', pg_temp.bal('bartek'), pg_temp.bal('Comp');
\echo #REFUSE desk blocks
CALL block_client(:S2, pg_temp.cl('bartek'), 'spam');
\echo #ACCEPT admin blocks bartek; the company he owns alone is blocked too
CALL block_client(:S1, pg_temp.cl('bartek'), 'spam');
SELECT 'after block', pg_temp.bal('bartek'), pg_temp.bal('Comp'), (SELECT status FROM companies WHERE id_company = :CO), (SELECT string_agg(action || ':' || cause, ',' ORDER BY id_block_record) FROM block_records);
SELECT 'cancelled', id_single_reservation IN (:bb_p_id_single_reservation, :cb_p_id_single_reservation), status, cancel_reason FROM single_reservations WHERE id_single_reservation IN (:bb_p_id_single_reservation, :cb_p_id_single_reservation);
\echo #REFUSE bartek session is gone
CALL change_profile(:B, 'Bartek', '+48 2');
\echo #REFUSE cara books for the blocked company
CALL book_single(:C, :CO, 2, pg_temp.t(4,15), pg_temp.t(4,16));
\echo #REFUSE block twice
CALL block_client(:S1, pg_temp.cl('bartek'), 'again');
\echo #ACCEPT admin makes cara the owner and unblocks the company
CALL reassign_company_owner(:S1, :CO, current_membership(pg_temp.u('cara'), :CO));
CALL unblock_client(:S1, pg_temp.cc(:CO), 'new owner');
CALL book_single(:C, :CO, 2, pg_temp.t(4,15), pg_temp.t(4,16));
SELECT 'roles', u.username, r.name FROM memberships m JOIN user_accounts u USING (id_user_account) JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now()) ORDER BY 2;
\echo #REFUSE reassign while cara is an active owner
CALL reassign_company_owner(:S1, :CO, current_membership(pg_temp.u('bartek'), :CO));
\echo #ACCEPT unblock bartek
CALL unblock_client(:S1, pg_temp.cl('bartek'), 'appeal');
\echo #REFUSE unblock twice
CALL unblock_client(:S1, pg_temp.cl('bartek'), 'appeal');

\echo ### settings
\echo #ACCEPT admin sets the change deadline to 2 hours
CALL set_setting(:S1, 'booking_change_deadline', '2 hours');
SELECT 'setting', setting('booking_change_deadline');
\echo #REFUSE unknown code, zero value, manager
CALL set_setting(:S1, 'nope', '1 hour');
CALL set_setting(:S1, 'repeat_grace', '0');
CALL set_setting(:M, 'repeat_grace', '7 days');

\echo ### reads
\echo #ACCEPT reads
SELECT 'mine', count(*), count(*) FILTER (WHERE status = 'cancelled') FROM my_reservations(:A);
SELECT 'balance', token_balance, tier, allowance_left, period_ends_at > now() FROM my_balance(:A);
SELECT 'company balance', token_balance FROM my_balance(:C, :CO);
SELECT 'members', username, role FROM company_members(:C, :CO);
SELECT 'free', string_agg(space_name || ':' || token_cost, ',') FROM find_free_spaces(:A, 1, pg_temp.t(1,10), pg_temp.t(1,11));
\echo #REFUSE a non-member reads the company
SELECT * FROM company_members(:A, :CO);
