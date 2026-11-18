--access
ALTER TABLE requests ADD COLUMN asked_by bigint;
ALTER TABLE requests ADD COLUMN decided_by bigint;
ALTER TABLE requests ADD COLUMN sent_to bigint;
ALTER TABLE requests ADD CONSTRAINT fk_requests_asked_by
    FOREIGN KEY (asked_by) REFERENCES user_account(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_requests_decided_by
    FOREIGN KEY (decided_by) REFERENCES user_account(id_user_account);
ALTER TABLE requests ADD CONSTRAINT fk_requests_asked_by
    FOREIGN KEY (sent_to) REFERENCES companies(id_company);

ALTER TABLE accesses_grant ADD COLUMN id_user_group bigint;
ALTER TABLE accesses_grant ADD COLUMN id_reservation bigint;
ALTER TABLE accesses_grant ADD COLUMN given_by bigint;
ALTER TABLE accesses_grant ADD COLUMN accepted_by bigint;
ALTER TABLE accesses_grant ADD CONSTRAINT fk_accesses_grant_user_group
    FOREIGN KEY (id_user_group) REFERENCES user_group(id_user_group);
ALTER TABLE accesses_grant ADD CONSTRAINT fk_accesses_reservation
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation);
ALTER TABLE accesses_grant ADD CONSTRAINT fk_accesses_grant_given_by
    FOREIGN KEY (given_by) REFERENCES user_accounts(id_user_account);
ALTER TABLE accesses_grant ADD CONSTRAINT fk_accesses_grant_accepted_by
    FOREIGN KEY (accepted_by) REFERENCES user_accounts(id_user_account);

ALTER TABLE entry_logs ADD COLUMN id_space bigint;
ALTER TABLE entry_logs ADD CONSTRAINT  fk_entry_logs_spaces
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);
ALTER TABLE entry_logs ADD CONSTRAINT  fk_entry_logs_access_token
    FOREIGN KEY (id_access_token) REFERENCES access_tokens(id_access_token);

ALTER TABLE access_tokens ADD COLUMN id_staff_member bigint;
ALTER TABLE access_tokens ADD COLUMN id_user_account bigint;
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_tokens_staff_members
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member);
ALTER TABLE access_tokens ADD CONSTRAINT fk_access_tokens_user_accounts
    FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);


ALTER TABLE access_requests ADD COLUMN id_space bigint;
ALTER TABLE access_requests ADD COLUMN id_user_account bigint;
ALTER TABLE access_requests ADD COLUMN id_user_group bigint;
ALTER TABLE access_requests ADD CONSTRAINT fk_access_requests_spaces
FOREIGN KEY (id_space) REFERENCES spaces(id_space);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_requests_user_accounts
FOREIGN KEY (id_user_account) REFERENCES user_accounts(id_user_account);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_requests_user_group
FOREIGN KEY (id_user_group) REFERENCES user_groups(id_user_group);
ALTER TABLE access_requests ADD CONSTRAINT fk_access_requests_requests
FOREIGN KEY (id_request) REFERENCES requests(id_request);

--building
ALTER TABLE floors ADD CONSTRAINT fk_th
    FOREIGN KEY(id_building) REFERENCES buildings(id_building);

ALTER TABLE rooms ADD CONSTRAINT fk_th
    FOREIGN KEY (id_building, floor_number) REFERENCES floors(id_building, floor_number);

ALTER TABLE spaces ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_building, floor_number, room_number) REFERENCES rooms(id_building, floor_number, room_number);
ALTER TABLE spaces ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_space_type) REFERENCES space_types(id_space_type);

ALTER TABLE opening_hours ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_building) REFERENCES buildings(id_building);

ALTER TABLE closed_days ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_building) REFERENCES buildings(id_building);

ALTER TABLE space_token_costs ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

ALTER TABLE out_of_order_periods ADD COLUMN id_staff_member bigint;
ALTER TABLE out_of_order_periods ADD CONSTRAINT fk_out_of_order_periods_staff_members
    FOREIGN KEY (id_staff_member) REFERENCES staff_member(id_staff_member);
ALTER TABLE out_of_order_periods ADD CONSTRAINT fk_sth
    FOREIGN KEY (id_space) REFERENCES spaces(id_space);

--client


--staff

ALTER TABLE staff_building_assignments ADD CONSTRAINT fk_staff_building
    FOREIGN KEY (id_staff_member) REFERENCES staff_members(id_staff_member),
    FOREIGN KEY (id_building) REFERENCES buildings(id_building);