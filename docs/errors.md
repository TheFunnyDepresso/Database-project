# Errors

Every refusal is raised with SQLSTATE `23000` (integrity_constraint_violation) and the message `rule: detail`, so the backend can read the rule name before the colon and show the detail. A call the backend has no right to make (a table, a helper function) fails with PostgreSQL's own permission error, SQLSTATE `42501`; that is a bug in the backend, not a user error. Plain table constraints (unique, check, foreign key) keep PostgreSQL's own SQLSTATE (`23505`, `23514`, `23503`) and name the constraint.

| Rule | Meaning (the detail names the ids and values) | Raised by |
| --- | --- | --- |
| access_token_lifetime | an access token is valid for … after it is issued | trg_access_token_lifetime |
| account_may_act | an account that is … can't do this | start_user_session, start_staff_session, log_in, staff_log_in |
| admin_has_every_permission | the system admin role keeps permission … | trg_admin_keeps_permissions, set_staff_role_permission |
| allowance_from_period | single … uses allowance but no paid period contains its start | take_allowance |
| append_only | rows of … are never changed or deleted | trg_append_only |
| booking_in_future | a booking starts in the future | booking_problem, create_periodic, pay_overdue_repeat |
| booking_not_out_of_order | the space is out of order then | booking_problem |
| booking_path | an individual booking has no request and no membership | trg_booking_path, trg_booking_member |
| booking_within_hours | the booking lies outside the opening hours, on a closed day or across midnight | booking_problem, trg_booking_check_periodic |
| change_deadline | single … can be changed or cancelled until … before it starts | single_for_client_action |
| change_from_today | changes take effect today or later | require_today_or_later |
| client_blockable | client … is already blocked or unknown | block_client_now |
| client_blocked | client … isn't blocked | unblock_client |
| code_lifetime | a … code lasts … | trg_code_lifetime |
| company_holds_space | the company has no booking of that space for that time | request_access, decide_request |
| company_permission | user … may not use … for company … | require_company_permission |
| currency_has_prices | currency … has no token price | check_currency_prices |
| currency_not_retired | … is retired | trg_payment_matches_item, trg_retired_currency |
| current_member | the membership isn't current | remove_member, set_member_role, transfer_ownership, request_reservation, request_access, reassign_company_owner, viewed_client |
| current_subscription | there is no subscription to change | change_tier, end_subscription, change_payment_method |
| dated_values_frozen | a row of … can change only before it becomes valid; add a new one instead | trg_dated_values_frozen |
| enough_tokens | buy … more tokens first | make_single_booking, change_single, create_periodic, pay_overdue_repeat |
| grandfathered_kind | name either a retired tier or a retired currency | end_grandfathered_subscriptions |
| grant_source | a grant on an individual reservation has no source and no group | trg_grant_source |
| grant_within_reservation | a grant lies inside the time of its reservation | grant_access |
| grants_check | the rights of the roles are wrong: lists every object, routine or role attribute that is off | grants.sql (build only) |
| group_member_in_company | a group member is a current member of the group's company | trg_group_member_in_company |
| invitation_not_member | an existing member of the company can't be invited | trg_invitation_not_member |
| invitee_active | only a verified, active user account can be invited | invite_member |
| invoice_frozen | invoice … is already issued | trg_invoice_frozen, trg_invoice_items_frozen |
| invoice_has_items | invoice … has no items | check_invoice_items |
| invoice_issued_now | an invoice is issued now, not at … | trg_invoice_frozen |
| invoice_payments | an invoice only holds payments of its own client | trg_invoice_payments |
| lead_longer_than_grace | repeat_lead_time must be longer than repeat_grace | trg_lead_longer_than_grace |
| log_in | the username or password is wrong | log_in, change_password, staff_log_in, change_staff_password |
| no_booking_overlap | the space is already booked then | booking_problem, trg_booking_check_periodic |
| no_delete | rows of … are never deleted | trg_no_delete |
| no_role_cycle | company role … would inherit from itself | trg_no_company_role_cycle, trg_no_staff_role_cycle |
| one_owner_per_company | company … would have no owner at … | check_company_owner |
| one_subtype_per_client | client … has … user accounts and companies, needs exactly 1 | check_client_subtype |
| one_subtype_per_request | request … has … reservation and access requests, needs exactly 1 | check_request_subtype |
| one_subtype_per_reservation | reservation … has … single and periodic rows, needs exactly 1 | check_reservation_subtype |
| one_system_admin | no system admin at … | check_system_admin |
| out_of_order_open | the out of order period has already ended | end_out_of_order |
| outline_place | only floors and rooms link to an outline | set_layout |
| own_group | a member asks only for a group they belong to | request_access |
| own_invitation | there is no pending invitation for this user | answer_invitation |
| own_payment_method | a subscription is paid with a payment method of its own client | trg_subscription_kept |
| own_reservation | user … may not change single … | single_for_client_action, end_periodic, may_give_access |
| owner_by_transfer | the owner role is given with transfer_ownership | set_member_role |
| owners_blocked | staff reassign the owner only when every owner is blocked | reassign_company_owner |
| password_length | a password has at least 8 characters | register_user, reset_password, change_password, change_staff_password, add_staff_member |
| payment_exists | there is no payment … | record_payment_result |
| payment_kept | payments are never deleted | trg_payment_update |
| payment_matches_item | a token payment equals the purchase total and currency | trg_payment_matches_item |
| payment_once | payment … is already … | record_payment_result |
| period_from_payment | period … needs a paid payment for it | trg_period_grid |
| period_on_grid | period … is not on the 30-day grid of subscription … | trg_period_grid, trg_payment_matches_item |
| periodic_end_earlier | the periodic reservation already ends on … | end_periodic |
| periodic_open | the periodic reservation has already ended | end_periodic |
| permission_exists | there is no staff permission … | set_staff_role_permission, set_company_role_permission |
| place_exists | there is no … … | retire_place, set_layout |
| place_kind | a place is a building, floor, room or space | retire_place, set_layout |
| planned_only | only a closed day that is still ahead can be removed | remove_closed_day, require_removed |
| price_snapshot | no token price is valid in … | trg_price_snapshot |
| price_snapshot_frozen | a token purchase never changes | trg_price_snapshot, trg_period_snapshot_frozen |
| repeat_expiry | single … can expire only after its periodic reservation is … overdue | trg_repeat_expiry |
| repeat_match | a repeat keeps its periodic reservation and its time | trg_repeat_match |
| request_pending | request … isn't pending | decide_request |
| request_space | a booking from a reservation request uses the requested space | trg_request_space |
| reservation_kept | a reservation keeps its client, booking path and creation time | trg_reservation_kept |
| role_name_kept | the system admin role keeps its name | change_staff_role, change_company_role |
| role_open | the role assignment has already ended | end_staff_role |
| setting_exists | there is no setting … | setting, set_setting |
| setting_kept | only the value and description of a setting change | trg_setting_kept |
| single_changeable | only a confirmed single that is not a repeat can be changed | change_single |
| single_cost | space … has no token cost | trg_single_cost, make_single_booking |
| single_cost_kept | the cost of a single changes only with its time | trg_single_cost |
| single_finished | single … ends at …, so it isn't finished yet | trg_single_finished |
| single_open | single … is already … | cancel_single, staff_cancel_single |
| single_tokens_paid | single … has spent … of its … bought tokens | check_single_tokens |
| space_capacity | the space is full | entry_problem, log_entry |
| space_kept | the space of a reservation never changes | trg_request_space |
| space_not_retired | the space (or its room, floor or building) is retired then | booking_problem, trg_booking_check_periodic |
| space_type_current | space type … is retired | add_space |
| staff_may_enter | the staff member has no entry permission in this building | entry_problem, log_entry |
| staff_permission | staff member … may not use …… | require_staff_permission, issue_staff_access_token |
| status_transition | a new … row starts as …, not … | trg_status_transition |
| subscription_kept | only the end, its reason and the payment method of a subscription change | trg_subscription_kept |
| subscription_starts_now | a subscription should start now, not at … | trg_subscription_start |
| tier_current | tier … is retired | start_subscription |
| tier_has_prices | tier … has no price in … | check_tier_prices |
| tier_position | a tier moves to a position between 1 and the number of tiers | change_tier_details |
| tier_price | tier … has no price in … | start_subscription |
| time_zone_frozen | building … has active or future reservations | trg_check_time_zone |
| token_entry_amount | a purchase adds its token count once its payment is paid | trg_token_entry_amount |
| unpaid_repeat | single … isn't an unpaid repeat | pay_overdue_repeat |
| user_may_enter | the user has no booking or grant for this space now | entry_problem, log_entry |
| valid_access_token | the access token is unknown, revoked or expired | entry_problem, log_entry |
| valid_session | the session is unknown, ended or expired | start_user_session, start_staff_session, current_user_account, current_staff_member |
| whole_hour_time_zone | … is not a known time zone a whole number of hours from UTC | trg_check_time_zone |
