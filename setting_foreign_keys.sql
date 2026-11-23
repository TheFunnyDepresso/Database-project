BEGIN TRANSACTION;

--access
ALTER TABLE requests ADD COLUMN id_asker_user_account bigint not null;
ALTER TABLE requests ADD COLUMN id_decider_user_account bigint;
ALTER TABLE requests ADD COLUMN id_receiver_company bigint not null;
ALTER TABLE requests ADD CONSTRAINT fk_request_asker_user_account
    FOREIGN KEY (id_asker_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_request_decider_user_account
    FOREIGN KEY (id_decider_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_request_receiver_company
    FOREIGN KEY (id_receiver_company) REFERENCES companies(id_company);

ALTER TABLE access_grants ADD COLUMN id_user_group bigint;
ALTER TABLE access_grants ADD COLUMN id_reservation bigint not null;
ALTER TABLE access_grants ADD COLUMN id_receiver_user_account bigint;
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_user_group
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_reservation
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_receiver_user_account
    FOREIGN KEY (id_receiver_user_account) REFERENCES user_accounts(id_user_account);

-- created by accepting an access request, or given directly by a member; exactly one
ALTER TABLE access_grants ADD COLUMN id_access_request bigint unique;
ALTER TABLE access_grants ADD COLUMN id_given_by_membership bigint;
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_access_request
    FOREIGN KEY (id_access_request) REFERENCES access_requests(id_access_request);
ALTER TABLE access_grants ADD CONSTRAINT fk_access_grant_given_by_membership
    FOREIGN KEY (id_given_by_membership) REFERENCES memberships(id_membership);
ALTER TABLE access_grants ADD CONSTRAINT chk_access_grant_one_source
    CHECK (num_nonnulls(id_access_request, id_given_by_membership) <= 1);

ALTER TABLE entry_logs ADD COLUMN id_space bigint not null;
ALTER TABLE entry_logs ADD CONSTRAINT  fk_entry_log_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

ALTER TABLE access_tokens ADD COLUMN id_staff_member bigint;
ALTER TABLE access_tokens ADD COLUMN id_user_account bigint;
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_token_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_token_user_account
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);


ALTER TABLE access_requests ADD COLUMN id_space bigint not null;
ALTER TABLE access_requests ADD COLUMN id_user_account bigint;
ALTER TABLE access_requests ADD COLUMN id_user_group bigint;
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_user_account
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_request_user_group
    FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group);

--building

ALTER TABLE out_of_order_periods ADD COLUMN id_staff_member bigint not null;
ALTER TABLE out_of_order_periods ADD CONSTRAINT fk_out_of_order_period_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);


--client

ALTER TABLE change_history_entries ADD COLUMN id_staff_member bigint;
ALTER TABLE change_history_entries ADD CONSTRAINT fk_change_history_entry_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);

ALTER TABLE block_notices ADD COLUMN id_staff_member bigint not null;
ALTER TABLE block_notices ADD CONSTRAINT fk_block_notice_staff_member
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);

-- a role change is made by the company's owner or, when the owner is blocked, by staff
ALTER TABLE membership_roles ADD COLUMN id_made_by_staff_member bigint;
ALTER TABLE membership_roles ADD CONSTRAINT fk_membership_role_made_by_staff_member
    FOREIGN KEY (id_made_by_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE membership_roles ADD CONSTRAINT chk_membership_role_made_by_one
    CHECK (num_nonnulls(id_made_by_user_account, id_made_by_staff_member) = 1);

--payment
ALTER TABLE invoices ADD COLUMN id_client bigint not null;
ALTER TABLE invoices ADD CONSTRAINT fk_invoice_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE subscriptions ADD COLUMN id_client bigint not null;
ALTER TABLE subscriptions ADD CONSTRAINT fk_subscriptions_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);
CREATE UNIQUE INDEX uq_subscription_active ON subscriptions (id_client) WHERE ends_on IS NULL;

ALTER TABLE token_purchases ADD COLUMN id_client bigint not null;
ALTER TABLE token_purchases ADD CONSTRAINT fk_token_purchase_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE payment_methods ADD COLUMN id_client bigint not null;
ALTER TABLE payment_methods ADD CONSTRAINT fk_payment_method_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

ALTER TABLE subscriptions ADD COLUMN id_payment_method bigint not null;
ALTER TABLE subscriptions ADD CONSTRAINT fk_subscription_payment_method
    FOREIGN KEY (id_payment_method) REFERENCES payment_methods(id_payment_method);

ALTER TABLE invoice_items ADD COLUMN id_payment bigint not null unique;
ALTER TABLE invoice_items ADD CONSTRAINT fk_invoice_item_payment
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment);

-- a payment pays for exactly one thing
ALTER TABLE payments ADD COLUMN id_token_purchase bigint;
ALTER TABLE payments ADD COLUMN id_subscription_month bigint;
ALTER TABLE payments ADD CONSTRAINT fk_payment_token_purchase
    FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase);
ALTER TABLE payments ADD CONSTRAINT fk_payment_subscription_month
    FOREIGN KEY (id_subscription_month) REFERENCES subscription_months(id_subscription_month);
ALTER TABLE payments ADD CONSTRAINT chk_payment_one_item
    CHECK (num_nonnulls(id_token_purchase, id_subscription_month) = 1);

ALTER TABLE token_balance_entries ADD COLUMN id_single_reservation bigint;
ALTER TABLE token_balance_entries ADD CONSTRAINT fk_token_balance_entry_single_reservation
    FOREIGN KEY (id_single_reservation) REFERENCES single_reservations(id_single_reservation);
-- the filled link is the reason; the sign of token_change gives the direction
ALTER TABLE token_balance_entries ADD CONSTRAINT chk_token_balance_entry_one_source
    CHECK (num_nonnulls(id_token_purchase, id_single_reservation, id_refund) = 1);

--reservation

ALTER TABLE single_reservations ADD COLUMN id_periodic_reservation bigint;
ALTER TABLE single_reservations ADD CONSTRAINT uq_single_reservation_repeat
    UNIQUE (id_periodic_reservation, starts_at);
ALTER TABLE single_reservations ADD CONSTRAINT fk_single_reservation_periodic_reservation
    FOREIGN KEY (id_periodic_reservation) REFERENCES periodic_reservations(id_periodic_reservation);

ALTER TABLE reservation_requests ADD COLUMN id_request bigint not null unique;
ALTER TABLE reservation_requests ADD CONSTRAINT fk_reservation_request_request
    FOREIGN KEY (id_request) REFERENCES requests(id_request);

ALTER TABLE single_reservations ADD COLUMN id_cancelled_by_staff_member bigint;
ALTER TABLE single_reservations ADD COLUMN id_cancelled_by_user_account bigint;
ALTER TABLE single_reservations ADD CONSTRAINT fk_single_reservation_cancelled_by_staff_member
    FOREIGN KEY (id_cancelled_by_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE single_reservations ADD CONSTRAINT fk_single_reservation_cancelled_by_user_account
    FOREIGN KEY (id_cancelled_by_user_account) REFERENCES user_accounts(id_user_account);
-- both empty when the system cancels
ALTER TABLE single_reservations ADD CONSTRAINT chk_single_reservation_cancelled_by_one
    CHECK (num_nonnulls(id_cancelled_by_staff_member, id_cancelled_by_user_account) <= 1);

ALTER TABLE reservations ADD COLUMN id_client bigint not null;
ALTER TABLE reservations ADD COLUMN id_space bigint not null;
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

-- company booking through an accepted request, or made directly by a member; never both
ALTER TABLE reservations ADD COLUMN id_reservation_request bigint unique;
ALTER TABLE reservations ADD COLUMN id_made_by_membership bigint;
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_reservation_request
    FOREIGN KEY (id_reservation_request) REFERENCES reservation_requests(id_reservation_request);
ALTER TABLE reservations ADD CONSTRAINT fk_reservation_made_by_membership
    FOREIGN KEY (id_made_by_membership) REFERENCES memberships(id_membership);
ALTER TABLE reservations ADD CONSTRAINT chk_reservation_one_booking_path
    CHECK (num_nonnulls(id_reservation_request, id_made_by_membership) <= 1);

ALTER TABLE reservation_requests ADD COLUMN id_space bigint not null;
ALTER TABLE reservation_requests ADD CONSTRAINT fk_reservation_request_space
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);
ALTER TABLE reservation_requests ADD CONSTRAINT uq_reservation_request_space
    UNIQUE (id_reservation_request, id_space);

--staff

ALTER TABLE block_records ADD COLUMN id_client bigint not null;
ALTER TABLE block_records ADD CONSTRAINT fk_block_record_client
    FOREIGN KEY (id_client) REFERENCES clients(id_client);

COMMIT;