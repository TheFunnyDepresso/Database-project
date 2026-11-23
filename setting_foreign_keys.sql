BEGIN TRANSACTION;

--access
ALTER TABLE requests ADD FOREIGN KEY (id_asker_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE requests ADD FOREIGN KEY (id_decider_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE requests ADD FOREIGN KEY (id_receiver_company) REFERENCES companies(id_company) ON DELETE RESTRICT;
ALTER TABLE access_grants ADD FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group) ON DELETE RESTRICT;
ALTER TABLE access_grants ADD FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation) ON DELETE RESTRICT;
ALTER TABLE access_grants ADD FOREIGN KEY (id_receiver_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE access_grants ADD FOREIGN KEY (id_access_request) REFERENCES access_requests(id_access_request) ON DELETE RESTRICT;
ALTER TABLE access_grants ADD FOREIGN KEY (id_given_by_membership) REFERENCES memberships(id_membership) ON DELETE RESTRICT;
ALTER TABLE entry_logs ADD FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT;
ALTER TABLE access_tokens ADD FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;
ALTER TABLE access_tokens ADD FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE access_requests ADD FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT;
ALTER TABLE access_requests ADD FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE access_requests ADD FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group) ON DELETE RESTRICT;

--building

ALTER TABLE out_of_order_periods ADD FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;

--client

ALTER TABLE change_history_entries ADD FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;
ALTER TABLE block_notices ADD FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;
ALTER TABLE membership_roles ADD FOREIGN KEY (id_made_by_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;

--payment
ALTER TABLE invoices ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;
ALTER TABLE subscriptions ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;
ALTER TABLE token_purchases ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;
ALTER TABLE payment_methods ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;
ALTER TABLE subscriptions ADD FOREIGN KEY (id_payment_method) REFERENCES payment_methods(id_payment_method) ON DELETE RESTRICT;
ALTER TABLE invoice_items ADD FOREIGN KEY (id_payment) REFERENCES payments(id_payment) ON DELETE RESTRICT;
ALTER TABLE payments ADD FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase) ON DELETE RESTRICT;
ALTER TABLE payments ADD FOREIGN KEY (id_subscription_month) REFERENCES subscription_months(id_subscription_month) ON DELETE RESTRICT;
ALTER TABLE token_balance_entries ADD FOREIGN KEY (id_single_reservation) REFERENCES single_reservations(id_single_reservation) ON DELETE RESTRICT;

--reservation

ALTER TABLE single_reservations ADD FOREIGN KEY (id_periodic_reservation) REFERENCES periodic_reservations(id_periodic_reservation) ON DELETE RESTRICT;
ALTER TABLE reservation_requests ADD FOREIGN KEY (id_request) REFERENCES requests(id_request) ON DELETE RESTRICT;
ALTER TABLE single_reservations ADD FOREIGN KEY (id_cancelled_by_staff_member) REFERENCES staff_members(id_staff_member) ON DELETE RESTRICT;
ALTER TABLE single_reservations ADD FOREIGN KEY (id_cancelled_by_user_account) REFERENCES user_accounts(id_user_account) ON DELETE RESTRICT;
ALTER TABLE reservations ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;
ALTER TABLE reservations ADD FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT;
ALTER TABLE reservations ADD FOREIGN KEY (id_made_by_membership) REFERENCES memberships(id_membership) ON DELETE RESTRICT;
ALTER TABLE reservation_requests ADD FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT;
ALTER TABLE reservations ADD FOREIGN KEY (id_reservation_request, id_space) REFERENCES reservation_requests(id_reservation_request, id_space) ON DELETE RESTRICT;

--staff

ALTER TABLE block_records ADD FOREIGN KEY (id_client) REFERENCES clients(id_client) ON DELETE RESTRICT;

COMMIT;