# Accounts and sessions

Users register, verify their email, log in and manage their account; staff log in with email and password. A log-in returns a session token that every later call takes as `p_token`.

Source: `procedures_accounts.sql`.

## register_user

Creates a client and an unverified user account with a bcrypt password hash, and a 6-digit email verification code.

```sql
PROCEDURE register_user(
    IN p_username text,
    IN p_full_name text,
    IN p_email text,
    IN p_phone_number text,
    IN p_password text,
    INOUT p_id_user_account bigint DEFAULT NULL,
    INOUT p_code text DEFAULT NULL
)
```

- Who: anyone (no session)
- Returns: p_id_user_account, p_code (send the code to the user by email; it is not stored in plain text)
- Refused with: password shorter than 8 characters; username or email already used; bad email or phone format

## request_verification_code

Makes a new verification code for an unverified account; earlier codes stop counting.

```sql
PROCEDURE request_verification_code(
    IN p_email text,
    INOUT p_code text DEFAULT NULL
)
```

- Who: anyone
- Returns: p_code, or NULL when the email has no unverified account
- Refused with: nothing (an unknown email just gets NULL)

## verify_email

Checks the newest unused verification code and makes the account active. A wrong code counts as a try; 5 wrong tries lock the code.

```sql
PROCEDURE verify_email(
    IN p_email text,
    IN p_code text,
    INOUT p_verified boolean DEFAULT NULL
)
```

- Who: anyone
- Returns: p_verified true or false
- Refused with: nothing; a wrong, used, expired or locked code gives false

## request_password_reset

Makes a reset code (30 minutes) for an active account.

```sql
PROCEDURE request_password_reset(
    IN p_email text,
    INOUT p_code text DEFAULT NULL
)
```

- Who: anyone
- Returns: p_code, or NULL for an unknown or inactive email
- Refused with: nothing

## reset_password

Checks the newest reset code, sets the new password and ends all the user's sessions.

```sql
PROCEDURE reset_password(
    IN p_email text,
    IN p_code text,
    IN p_new_password text,
    INOUT p_reset boolean DEFAULT NULL
)
```

- Who: anyone
- Returns: p_reset true or false
- Refused with: new password shorter than 8 characters

## log_in

Checks the username and password and starts a user session (7 days, extended on every use).

```sql
PROCEDURE log_in(
    IN p_username text,
    IN p_password text,
    INOUT p_token text DEFAULT NULL
)
```

- Who: anyone
- Returns: p_token: the session token the backend passes to every user procedure
- Refused with: log_in (wrong username or password, or the account is blocked)

## log_out

Ends the session.

```sql
PROCEDURE log_out(
    IN p_token text
)
```

- Who: the session owner

## change_profile

Changes the user's full name and phone number.

```sql
PROCEDURE change_profile(
    IN p_token text,
    IN p_full_name text,
    IN p_phone_number text
)
```

- Who: the user
- Refused with: valid_session

## change_password

Changes the password after checking the old one; ends the user's other sessions.

```sql
PROCEDURE change_password(
    IN p_token text,
    IN p_old_password text,
    IN p_new_password text
)
```

- Who: the user
- Refused with: log_in (old password wrong), password_length

## staff_log_in

Checks email and password of an employed staff member and starts a staff session (8 hours, extended on use).

```sql
PROCEDURE staff_log_in(
    IN p_email text,
    IN p_password text,
    INOUT p_token text DEFAULT NULL
)
```

- Who: staff
- Returns: p_token: the staff session token
- Refused with: log_in

## staff_log_out

Ends the staff session.

```sql
PROCEDURE staff_log_out(
    IN p_token text
)
```

- Who: the session owner

## change_staff_password

Changes the staff member's own password; ends their other sessions.

```sql
PROCEDURE change_staff_password(
    IN p_token text,
    IN p_old_password text,
    IN p_new_password text
)
```

- Who: the staff member
- Refused with: log_in, password_length
