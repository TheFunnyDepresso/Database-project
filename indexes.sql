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

COMMIT;