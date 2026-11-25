\set ON_ERROR_STOP 0
\set VERBOSITY terse
BEGIN;
INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('Admin','admin@x.pl','\x00','2026-01-01',crypt('adminpass1',gen_salt('bf'))),('Desk','desk@x.pl','\x00','2026-01-01',crypt('deskpass1',gen_salt('bf')));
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
INSERT INTO staff_permissions(code,is_building_level) VALUES ('invoice.issue',false),('reservation.cancel',true),('reservation.cancel_any',false),('space.enter',true),('space.enter_any',false);
INSERT INTO staff_roles(name) VALUES ('system admin'),('desk');
INSERT INTO staff_role_permissions SELECT 1, id_staff_permission FROM staff_permissions WHERE code IN ('invoice.issue','reservation.cancel_any','space.enter_any') ON CONFLICT DO NOTHING;
INSERT INTO staff_role_assignments(id_staff_member,id_staff_role,starts_at) VALUES (1,1,'2026-01-01'),(2,2,'2026-01-01');
COMMIT;
CREATE FUNCTION pg_temp.t(d int, h int, tz text DEFAULT 'Europe/Warsaw') RETURNS timestamptz LANGUAGE sql AS $$ SELECT ((current_date + d) + make_time(h,0,0)) AT TIME ZONE tz $$;
CREATE FUNCTION pg_temp.u(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT id_user_account FROM user_accounts WHERE username = n $$;
CREATE FUNCTION pg_temp.bal(n text) RETURNS integer LANGUAGE sql AS $$ SELECT token_balance FROM clients c WHERE id_client = coalesce((SELECT id_client FROM user_accounts WHERE username = n),(SELECT id_client FROM companies WHERE name = n)) $$;
CREATE FUNCTION pg_temp.left_(n text) RETURNS integer LANGUAGE sql AS $$ SELECT allowance_available((SELECT id_client FROM user_accounts WHERE username = n), now()) $$;
CREATE FUNCTION pg_temp.m(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT max(id_membership) FROM memberships WHERE id_user_account = pg_temp.u(n) $$;
CREATE FUNCTION pg_temp.res(s bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_reservation FROM single_reservations WHERE id_single_reservation = s $$;
CREATE FUNCTION pg_temp.first(p bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_single_reservation FROM single_reservations WHERE id_periodic_reservation = p ORDER BY starts_at LIMIT 1 $$;
CREATE FUNCTION pg_temp.cl(n text) RETURNS bigint LANGUAGE sql AS $$ SELECT id_client FROM user_accounts WHERE username = n $$;
CREATE FUNCTION pg_temp.last(p bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT id_single_reservation FROM single_reservations WHERE id_periodic_reservation = p ORDER BY starts_at DESC LIMIT 1 $$;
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

\echo ### companies
\echo #ACCEPT create company
CALL create_company(:B,'Comp','Comp sp. z o.o.','comp@x.pl',NULL) \gset co_
\set CO :co_p_id_company
\echo #REFUSE anna is not a member and invites
CALL invite_member(:A, :CO, 'dan@x.pl', company_role('employee'));
\echo #ACCEPT owner invites anna as employee and cara as manager
CALL invite_member(:B, :CO, 'anna@x.pl', company_role('employee')) \gset i1_
CALL invite_member(:B, :CO, 'cara@x.pl', company_role('manager')) \gset i2_
\echo #REFUSE dan answers the invitation of anna
CALL answer_invitation(:D, :i1_p_id_invitation, true);
\echo #ACCEPT both accept
CALL answer_invitation(:A, :i1_p_id_invitation, true);
CALL answer_invitation(:C, :i2_p_id_invitation, true);
SELECT 'members', u.username, r.name FROM memberships m JOIN user_accounts u USING (id_user_account) JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now()) ORDER BY 2;
\echo #REFUSE employee anna invites
CALL invite_member(:A, :CO, 'dan@x.pl', company_role('employee'));
\echo #REFUSE manager cara invites a manager
CALL invite_member(:C, :CO, 'dan@x.pl', company_role('manager'));
\echo #ACCEPT manager cara invites dan as employee
CALL invite_member(:C, :CO, 'dan@x.pl', company_role('employee')) \gset i3_
CALL answer_invitation(:D, :i3_p_id_invitation, true);
\echo #REFUSE manager cara changes a role
CALL set_member_role(:C, current_membership(pg_temp.u('anna'), :CO), company_role('manager'));
\echo #REFUSE owner role through set_member_role
CALL set_member_role(:B, current_membership(pg_temp.u('anna'), :CO), company_role('owner'));
\echo #ACCEPT owner makes anna a manager
CALL set_member_role(:B, current_membership(pg_temp.u('anna'), :CO), company_role('manager'));
SELECT 'anna role', r.name FROM company_roles r WHERE id_company_role = membership_role_at(current_membership(pg_temp.u('anna'), :CO), now());
\echo #ACCEPT group made by cara with dan in it
CALL create_user_group(:C, :CO, 'Team', NULL) \gset g_
CALL add_group_member(:C, :g_p_id_user_group, pg_temp.u('dan'));
\echo #REFUSE employee dan manages a group
CALL create_user_group(:D, :CO, 'Other', NULL);
\echo #REFUSE a non-member joins the group
CALL add_group_member(:C, :g_p_id_user_group, pg_temp.u('eve'));

\echo ### company billing and requests
\echo #REFUSE employee dan buys company tokens
CALL buy_tokens(:D, :CO, 'PLN', 500);
\echo #ACCEPT owner buys 500 tokens, paid
CALL buy_tokens(:B, :CO, 'PLN', 500) \gset p1_
SELECT 'payment amount', amount FROM payments WHERE id_payment = :p1_p_id_payment;
CALL record_payment_result(:p1_p_id_payment, true, 'tx1');
\echo #ACCEPT same paid result again is a no-op
CALL record_payment_result(:p1_p_id_payment, true, 'tx1');
\echo #REFUSE a different result for a final payment
CALL record_payment_result(:p1_p_id_payment, false, NULL);
SELECT 'company balance', pg_temp.bal('Comp');
\echo #REFUSE request in the past
CALL request_reservation(:D, :CO, 2, pg_temp.t(-1,10), pg_temp.t(-1,12));
\echo #REFUSE eve, not a member, requests
CALL request_reservation(:E, :CO, 2, pg_temp.t(1,10), pg_temp.t(1,12));
\echo #ACCEPT dan requests S2 tomorrow 10-12
CALL request_reservation(:D, :CO, 2, pg_temp.t(1,10), pg_temp.t(1,12)) \gset r1_
\echo #REFUSE employee dan decides
CALL decide_request(:D, :r1_p_id_request, true);
\echo #ACCEPT manager cara grants it
CALL decide_request(:C, :r1_p_id_request, true, 'ok') \gset dr1_
SELECT 'company booking', s.token_cost, s.allowance_part, s.bought_part, s.status, r.id_reservation_request IS NOT NULL FROM single_reservations s JOIN reservations r USING (id_reservation) WHERE id_single_reservation = :dr1_p_id_created;
SELECT 'company balance', pg_temp.bal('Comp');
\echo #REFUSE a decided request again
CALL decide_request(:C, :r1_p_id_request, false);
\echo #REFUSE dan asks for access outside the company booking
CALL request_access(:D, :CO, 2, pg_temp.t(1,12), pg_temp.t(1,13), NULL);
\echo #REFUSE dan asks for a group he is not in
CALL create_user_group(:C, :CO, 'Empty', NULL) \gset g2_
CALL request_access(:D, :CO, 2, pg_temp.t(1,10), pg_temp.t(1,11), :g2_p_id_user_group);
\echo #ACCEPT dan asks for access for his group, cara grants
CALL request_access(:D, :CO, 2, pg_temp.t(1,10), pg_temp.t(1,11), :g_p_id_user_group) \gset ar1_
CALL decide_request(:C, :ar1_p_id_request, true) \gset dr2_
SELECT 'grant', id_user_group IS NOT NULL, id_access_request IS NOT NULL, starts_at = pg_temp.t(1,10) FROM access_grants WHERE id_access_grant = :dr2_p_id_created;
\echo #ACCEPT anna (manager) grants eve direct access, then revokes
CALL grant_access(:A, pg_temp.res(:dr1_p_id_created), pg_temp.u('eve'), NULL, pg_temp.t(1,11), pg_temp.t(1,12)) \gset ag1_
CALL revoke_access(:A, :ag1_p_id_access_grant);
SELECT 'revoked', revoked_at IS NOT NULL, id_given_by_membership IS NOT NULL FROM access_grants WHERE id_access_grant = :ag1_p_id_access_grant;
\echo #REFUSE grant longer than the booking
CALL grant_access(:A, pg_temp.res(:dr1_p_id_created), pg_temp.u('eve'), NULL, pg_temp.t(1,11), pg_temp.t(1,13));
\echo #REFUSE employee dan grants access
CALL grant_access(:D, pg_temp.res(:dr1_p_id_created), pg_temp.u('eve'), NULL, pg_temp.t(1,11), pg_temp.t(1,12));
\echo #ACCEPT dan has a pending request, then the owner removes him
CALL request_reservation(:D, :CO, 2, pg_temp.t(2,10), pg_temp.t(2,12)) \gset r2_
\echo #REFUSE manager cara removes a member
CALL remove_member(:C, current_membership(pg_temp.u('dan'), :CO));
CALL remove_member(:B, pg_temp.m('dan'));
SELECT 'after removal', (SELECT status FROM requests WHERE id_request = :r2_p_id_request), (SELECT count(*) FROM group_memberships WHERE ends_on IS NULL AND id_user_account = pg_temp.u('dan')), current_membership(pg_temp.u('dan'), :CO) IS NULL;
\echo #REFUSE removed dan requests
CALL request_reservation(:D, :CO, 2, pg_temp.t(2,10), pg_temp.t(2,12));
\echo #REFUSE transfer to a removed member
CALL transfer_ownership(:B, :CO, pg_temp.m('dan'));
\echo #ACCEPT owner bartek gives the company to anna
CALL transfer_ownership(:B, :CO, current_membership(pg_temp.u('anna'), :CO));
SELECT 'roles now', u.username, r.name FROM memberships m JOIN user_accounts u USING (id_user_account) JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now()) WHERE m.removed_on IS NULL ORDER BY 2;
\echo #REFUSE bartek (now employee) removes cara
CALL remove_member(:B, current_membership(pg_temp.u('cara'), :CO));

\echo ### individual billing
CALL save_payment_method(:A, NULL, 'pm_anna', '4242') \gset pm_
\echo #ACCEPT anna starts Personal and pays
CALL start_subscription(:A, NULL, 1, 'PLN', :pm_p_id_payment_method) \gset sp1_
CALL record_payment_result(:sp1_p_id_payment, true, 'tx2');
SELECT 'allowance', pg_temp.left_('anna');
CALL buy_tokens(:A, NULL, 'PLN', 100) \gset tp1_
CALL record_payment_result(:tp1_p_id_payment, true, 'tx3');
SELECT 'anna balance', pg_temp.bal('anna');

\echo ### bookings
\echo #ACCEPT anna books S1 tomorrow 10-12 and 13-20
CALL book_single(:A, NULL, 1, pg_temp.t(1,10), pg_temp.t(1,12)) \gset bk1_
CALL book_single(:A, NULL, 1, pg_temp.t(1,13), pg_temp.t(1,20)) \gset bk2_
SELECT 'after two', pg_temp.left_('anna'), pg_temp.bal('anna');
\echo #REFUSE S3 8-12 costs 240, anna has 60 + 100
CALL book_single(:A, NULL, 3, pg_temp.t(1,8), pg_temp.t(1,12));
\echo #REFUSE overlap
CALL book_single(:A, NULL, 1, pg_temp.t(1,11), pg_temp.t(1,12));
\echo #ACCEPT anna books S3 8-10 (120: 60 allowance + 60 tokens)
CALL book_single(:A, NULL, 3, pg_temp.t(1,8), pg_temp.t(1,10)) \gset bk3_
SELECT 'after three', pg_temp.left_('anna'), pg_temp.bal('anna');
\echo #REFUSE change bk1 to 10-13 (180: 120 allowance back, 60 tokens but only 40)
CALL change_single(:A, :bk1_p_id_single_reservation, pg_temp.t(1,10), pg_temp.t(1,13));
SELECT 'changed', token_cost, allowance_part, bought_part, pg_temp.left_('anna'), pg_temp.bal('anna') FROM single_reservations WHERE id_single_reservation = :bk1_p_id_single_reservation;
\echo #REFUSE change into the other booking
CALL change_single(:A, :bk1_p_id_single_reservation, pg_temp.t(1,10), pg_temp.t(1,14));
\echo #REFUSE bartek changes or cancels the booking of anna
CALL change_single(:B, :bk1_p_id_single_reservation, pg_temp.t(1,10), pg_temp.t(1,11));
CALL cancel_single(:B, :bk1_p_id_single_reservation);
\echo #ACCEPT change bk1 to 10-11 (60 allowance, 60 allowance back)
CALL change_single(:A, :bk1_p_id_single_reservation, pg_temp.t(1,10), pg_temp.t(1,11));
SELECT 'changed back', token_cost, allowance_part, bought_part, pg_temp.left_('anna'), pg_temp.bal('anna') FROM single_reservations WHERE id_single_reservation = :bk1_p_id_single_reservation;
\echo #ACCEPT cancel bk2 returns 420 allowance
CALL cancel_single(:A, :bk2_p_id_single_reservation, 'plans changed');
SELECT 'after cancel', pg_temp.left_('anna'), pg_temp.bal('anna');
\echo #REFUSE cancel twice
CALL cancel_single(:A, :bk2_p_id_single_reservation);
\echo #REFUSE change within the deadline
CALL book_single(:A, NULL, 4, date_trunc('hour', now()) + interval '1 hour', date_trunc('hour', now()) + interval '2 hours') \gset bk4_
CALL change_single(:A, :bk4_p_id_single_reservation, date_trunc('hour', now()) + interval '1 hour', date_trunc('hour', now()) + interval '3 hours');
CALL cancel_single(:A, :bk4_p_id_single_reservation);

\echo ### periodic
\echo #ACCEPT anna books S2 every Friday 10-11 from today
CALL create_periodic(:A, NULL, 2, 5, '10:00', '11:00', current_date, NULL) \gset pr1_
SELECT 'repeats', count(*), sum(allowance_part), sum(bought_part), min(status::text), max(status::text) FROM single_reservations WHERE id_periodic_reservation = :pr1_p_id_periodic_reservation;
SELECT 'left', pg_temp.left_('anna');
\echo #REFUSE periodic starting yesterday
CALL create_periodic(:A, NULL, 2, 6, '10:00', '11:00', current_date - 1, NULL);
\echo #ACCEPT end it after the next week
CALL end_periodic(:A, :pr1_p_id_periodic_reservation, current_date + 8);
SELECT 'after end', status::text, count(*) FROM single_reservations WHERE id_periodic_reservation = :pr1_p_id_periodic_reservation GROUP BY 2 ORDER BY 2;
SELECT 'left', pg_temp.left_('anna'), (SELECT status FROM periodic_reservations WHERE id_periodic_reservation = :pr1_p_id_periodic_reservation);
\echo #REFUSE moving a repeat
CALL change_single(:A, pg_temp.first(:pr1_p_id_periodic_reservation), pg_temp.t(2,10), pg_temp.t(2,11));
\echo #REFUSE a later end than the one set
CALL end_periodic(:A, :pr1_p_id_periodic_reservation, current_date + 20);
\echo #ACCEPT end it today instead
CALL end_periodic(:A, :pr1_p_id_periodic_reservation);
SELECT 'ended today', status, ends_on = current_date FROM periodic_reservations WHERE id_periodic_reservation = :pr1_p_id_periodic_reservation;
\echo #REFUSE end it again
CALL end_periodic(:A, :pr1_p_id_periodic_reservation);
\echo #REFUSE eve with no tokens cannot start a periodic
CALL create_periodic(:E, NULL, 3, 6, '10:00', '11:00', current_date, NULL);
\echo #ACCEPT eve buys 240 and every repeat of the next 28 days is paid at once
CALL buy_tokens(:E, NULL, 'PLN', 240) \gset tp3_
CALL record_payment_result(:tp3_p_id_payment, true, 'tx3b');
CALL create_periodic(:E, NULL, 3, 6, '10:00', '11:00', current_date, NULL) \gset pr2_
SELECT 'eve repeats', status::text, count(*) FROM single_reservations WHERE id_periodic_reservation = :pr2_p_id_periodic_reservation GROUP BY 2;
SELECT 'eve periodic', status, pg_temp.bal('eve') FROM periodic_reservations WHERE id_periodic_reservation = :pr2_p_id_periodic_reservation;
\echo #ACCEPT a later repeat she cannot pay is unpaid and the periodic is overdue
SELECT 'later repeats', create_repeats(:pr2_p_id_periodic_reservation, now() + interval '35 days');
SELECT 'eve periodic', status FROM periodic_reservations WHERE id_periodic_reservation = :pr2_p_id_periodic_reservation;
\echo #REFUSE paying a repeat with no tokens
CALL pay_overdue_repeat(:E, pg_temp.last(:pr2_p_id_periodic_reservation));
\echo #ACCEPT eve buys 60 and pays it
CALL buy_tokens(:E, NULL, 'PLN', 60) \gset tp2_
CALL record_payment_result(:tp2_p_id_payment, true, 'tx4');
CALL pay_overdue_repeat(:E, pg_temp.last(:pr2_p_id_periodic_reservation));
SELECT 'eve after pay', pg_temp.bal('eve'), (SELECT string_agg(status::text, ',' ORDER BY starts_at) FROM single_reservations WHERE id_periodic_reservation = :pr2_p_id_periodic_reservation), (SELECT status FROM periodic_reservations WHERE id_periodic_reservation = :pr2_p_id_periodic_reservation);
\echo #REFUSE paying a confirmed repeat
CALL pay_overdue_repeat(:E, pg_temp.last(:pr2_p_id_periodic_reservation));

\echo ### staff
\echo #REFUSE desk staff issues an invoice
CALL issue_invoice(:S2, pg_temp.cl('anna'), 'FV/1', ARRAY[:sp1_p_id_payment, :tp1_p_id_payment]::bigint[]);
\echo #ACCEPT admin issues the invoice of anna
CALL issue_invoice(:S1, pg_temp.cl('anna'), 'FV/1', ARRAY[:sp1_p_id_payment, :tp1_p_id_payment]::bigint[]) \gset inv_
SELECT 'invoice', billing_data_copy, (SELECT count(*) FROM invoice_items WHERE id_invoice = :inv_p_id_invoice) FROM invoices WHERE id_invoice = :inv_p_id_invoice;
\echo #REFUSE desk staff cancels a booking
CALL staff_cancel_single(:S2, :dr1_p_id_created, 'leak');
\echo #ACCEPT admin cancels the company booking, 120 tokens back
CALL staff_cancel_single(:S1, :dr1_p_id_created, 'leak');
SELECT 'company balance', pg_temp.bal('Comp');

\echo ### doors
\echo #REFUSE desk staff gets an access token
CALL issue_staff_access_token(:S2);
CALL issue_staff_access_token(:S1) \gset sat_
CALL issue_access_token(:A) \gset aat_
CALL issue_access_token(:C) \gset cat_
CALL issue_access_token(:B) \gset bat_
SET session_replication_role = replica;
UPDATE single_reservations SET starts_at = date_trunc('hour', now()), ends_at = date_trunc('hour', now()) + interval '1 hour' WHERE id_single_reservation = :bk4_p_id_single_reservation;
SET session_replication_role = origin;
CALL grant_access(:A, pg_temp.res(:bk4_p_id_single_reservation), pg_temp.u('cara'), NULL, date_trunc('hour', now()), date_trunc('hour', now()) + interval '1 hour');
\echo #ACCEPT anna enters S4 in her booking
CALL log_entry(:'aat_p_access_token', 4, 'in');
\echo #REFUSE bartek has no booking or grant
CALL log_entry(:'bat_p_access_token', 4, 'in');
\echo #REFUSE cara has a grant but S4 is full
CALL log_entry(:'cat_p_access_token', 4, 'in');
\echo #ACCEPT anna leaves, cara enters, admin enters S1
CALL log_entry(:'aat_p_access_token', 4, 'out');
CALL log_entry(:'cat_p_access_token', 4, 'in');
CALL log_entry(:'sat_p_access_token', 1, 'in');
\echo #REFUSE a made-up token
CALL log_entry('nope', 4, 'out');
SELECT 'entries', count(*) FROM entry_logs;

\echo ### tier change and end
\echo #ACCEPT anna changes to Professional
CALL change_tier(:A, NULL, 2) \gset ct_
SELECT 'subs', id_tier, ends_at IS NOT NULL, end_reason FROM subscriptions WHERE id_client = (SELECT id_client FROM user_accounts WHERE username='anna') ORDER BY id_subscription;
CALL record_payment_result(:ct_p_id_payment, true, 'tx5');
SELECT 'allowance pro', pg_temp.left_('anna');
\echo #ACCEPT anna ends it; then undoes the end
CALL end_subscription(:A, NULL);
SELECT 'ending', end_reason, ends_at > now() + interval '29 days' FROM subscriptions WHERE id_subscription = current_subscription((SELECT id_client FROM user_accounts WHERE username='anna'));
CALL start_subscription(:A, NULL, 2, 'PLN', :pm_p_id_payment_method);
SELECT 'undone', end_reason IS NULL, ends_at IS NULL FROM subscriptions WHERE id_subscription = current_subscription((SELECT id_client FROM user_accounts WHERE username='anna'));
\echo #REFUSE eve changes a tier she does not have
CALL change_tier(:E, NULL, 2);
