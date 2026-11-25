BEGIN TRANSACTION;

CREATE INDEX idx_reservations_id_client ON reservations (id_client);
CREATE INDEX idx_periodic_reservations_id_space ON periodic_reservations (id_space);
CREATE INDEX idx_memberships_id_company ON memberships (id_company);
CREATE INDEX idx_token_balance_entries_id_single_reservation ON token_balance_entries (id_single_reservation);
CREATE INDEX idx_invoice_items_id_invoice ON invoice_items (id_invoice);
CREATE INDEX idx_access_grants_id_receiver_user_account ON access_grants (id_receiver_user_account);
CREATE INDEX idx_access_grants_id_user_group ON access_grants (id_user_group);
CREATE INDEX idx_group_memberships_id_user_account ON group_memberships (id_user_account);
CREATE INDEX idx_entry_logs_id_space_occurred_at ON entry_logs (id_space, occurred_at);

CREATE INDEX idx_user_sessions_id_user_account ON user_sessions (id_user_account);
CREATE INDEX idx_staff_sessions_id_staff_member ON staff_sessions (id_staff_member);
CREATE INDEX idx_one_time_codes_id_user_account ON one_time_codes (id_user_account);
CREATE INDEX idx_access_tokens_id_user_account ON access_tokens (id_user_account);
CREATE INDEX idx_access_tokens_id_staff_member ON access_tokens (id_staff_member);
CREATE INDEX idx_invitations_id_recipient_user_account ON invitations (id_recipient_user_account);
CREATE INDEX idx_requests_id_asker_user_account ON requests (id_asker_user_account);
CREATE INDEX idx_requests_id_receiver_company ON requests (id_receiver_company);
CREATE INDEX idx_access_grants_id_reservation ON access_grants (id_reservation);
CREATE INDEX idx_invoices_id_client ON invoices (id_client);
CREATE INDEX idx_payment_methods_id_client ON payment_methods (id_client);
CREATE INDEX idx_token_purchases_id_client ON token_purchases (id_client);
CREATE INDEX idx_staff_payments_id_staff_member ON staff_payments (id_staff_member);
CREATE INDEX idx_payments_id_token_purchase ON payments (id_token_purchase);
CREATE INDEX idx_payments_id_subscription ON payments (id_subscription);
CREATE INDEX idx_subscriptions_id_client ON subscriptions (id_client);
CREATE INDEX idx_change_history_entries_changed_table
    ON change_history_entries (changed_table, id_change_history_entry);

COMMIT;