BEGIN TRANSACTION;

--access
ALTER TABLE requests ADD COLUMN id_asker_user_account bigint;
ALTER TABLE requests ADD COLUMN id_decider_user_account bigint;
ALTER TABLE requests ADD COLUMN sent_to bigint;
ALTER TABLE requests ADD CONSTRAINT fk_request_asker_user_account
    FOREIGN KEY (id_asker_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_request_decider_user_account
    FOREIGN KEY (id_decider_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_request_sent_to
    FOREIGN KEY (sent_to) REFERENCES companies(id_company);

ALTER TABLE access_grants ADD COLUMN id_user_group bigint;
ALTER TABLE access_grants ADD COLUMN id_reservation bigint;
ALTER TABLE access_grants ADD COLUMN id_giver_user_account bigint;
ALTER TABLE access_grants ADD COLUMN accepted_by bigint;
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_user_group
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_reservation
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_giver_user_account
    FOREIGN KEY (id_giver_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_accepted_by
    FOREIGN KEY (accepted_by) REFERENCES user_accounts(id_user_account);

ALTER TABLE entry_logs ADD COLUMN id_space bigint;
ALTER TABLE entry_logs ADD CONSTRAINT  fk_entry_log_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

ALTER TABLE access_tokens ADD COLUMN id_staff_member bigint;
ALTER TABLE access_tokens ADD COLUMN id_user_account bigint;
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_token_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_token_user_account
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);


ALTER TABLE access_requests ADD COLUMN id_space bigint;
ALTER TABLE access_requests ADD COLUMN id_user_account bigint;
ALTER TABLE access_requests ADD COLUMN id_user_group bigint;
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_user_account
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_user_group
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group);

--building

ALTER TABLE out_of_order_periods ADD COLUMN id_staff_member bigint;
ALTER TABLE out_of_order_periods ADD CONSTRAINT fk_out_of_order_period_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);


--client

ALTER TABLE change_history_entries ADD COLUMN id_staff_member bigint;
ALTER TABLE change_history_entries ADD CONSTRAINT fk_change_history_entry_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);

ALTER TABLE block_notices ADD COLUMN id_staff_member bigint;
ALTER TABLE block_notices ADD CONSTRAINT fk_block_notice_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);

--payment
ALTER TABLE invoices ADD COLUMN id_client bigint;
ALTER TABLE invoices ADD CONSTRAINT fk_invoice_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE subscriptions ADD COLUMN id_client bigint;
ALTER TABLE subscriptions ADD CONSTRAINT fk_subscriptions_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE token_purchases ADD COLUMN id_client bigint;
ALTER TABLE token_purchases ADD CONSTRAINT fk_token_purchase_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE payment_methods ADD COLUMN id_client bigint;
ALTER TABLE payment_methods ADD CONSTRAINT fk_payment_method_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE token_balance_entries ADD COLUMN id_client bigint;
ALTER TABLE token_balance_entries ADD COLUMN id_single_reservation bigint;
ALTER TABLE token_balance_entries ADD CONSTRAINT fk_token_balance_entry_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);
ALTER TABLE token_balance_entries ADD CONSTRAINT fk_token_balance_entry_single_reservation
    FOREIGN KEY (id_single_reservation) REFERENCES single_reservations(id_single_reservation);

--reservation

ALTER TABLE single_reservations ADD COLUMN id_cancelled_by_staff_member bigint;
ALTER TABLE single_reservations ADD COLUMN id_cancelled_by_user_account bigint;
ALTER TABLE single_reservations ADD CONSTRAINT fk_single_reservation_cancelled_by_staff_member
    FOREIGN KEY (id_cancelled_by_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE single_reservations ADD CONSTRAINT fk_single_reservation_cancelled_by_user_account
    FOREIGN KEY (id_cancelled_by_user_account) REFERENCES user_accounts(id_user_account);

ALTER TABLE reservations ADD COLUMN id_client bigint;
ALTER TABLE reservations ADD COLUMN id_space bigint;
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

ALTER TABLE reservation_requests ADD COLUMN id_space bigint;
ALTER TABLE reservation_requests ADD CONSTRAINT fk_reservation_request_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

--staff

ALTER TABLE staff_building_assignments ADD CONSTRAINT fk_staff_building_assignment_building
    FOREIGN KEY (id_building) REFERENCES buildings(id_building);

ALTER TABLE block_records ADD COLUMN id_client bigint;
ALTER TABLE block_records ADD CONSTRAINT fk_block_record_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

COMMIT;