# Bearer-token demo authentication

laravel bin has a small bootstrap-key login flow implemented in handwritten x86-64 machine code. It is a local proof of concept and is not production authentication.

## Flow

- `POST /api/login` accepts the raw 32-byte key in `config/auth.key` as its request body. On a match, Linux `getrandom(2)` supplies 16 random bytes, returned as 32 lowercase hexadecimal characters in JSON.
- `GET /api/user` requires `Authorization: Bearer <token>`. An active token receives the demo user JSON; missing, malformed, expired-by-log-state, or unknown tokens receive `401` JSON.
- `POST /api/logout` requires an active bearer token and appends a revocation event. Reusing the token then receives `401`.
- The most recent log record is the only active session. A subsequent login invalidates the prior token. The state survives process restarts because each request checks the persisted final record.

Create the key and log with `scripts/init-auth.sh`. The key is 32 random bytes and both files use mode 0600. The log path is `data/auth.log`; Compose mounts `data/` as persistent writable storage. The service binds inside the container while Compose publishes host port 18081 on all interfaces by default. Set `LARAVEL_BIN_BIND=127.0.0.1` to restrict it to the host loopback interface.

A quick manual run after `docker compose up -d`:

```sh
curl -i -H 'Content-Type: application/octet-stream' \
  --data-binary @config/auth.key http://10.10.20.21:18081/api/login
curl -i -H 'Authorization: Bearer TOKEN_FROM_LOGIN' \
  http://10.10.20.21:18081/api/user
curl -i -X POST -H 'Authorization: Bearer TOKEN_FROM_LOGIN' \
  http://10.10.20.21:18081/api/logout
```

`tests/smoke.sh` automates valid and invalid login, protected access, restart persistence, logout, and revocation checks on an unrestricted Linux x86-64 host. It uses a temporary copy of the binary, key, and log so it does not overwrite the running application’s auth log.

## Append-only token log

The log is a sequence of fixed 40-byte records. The server seeks to the final record for validation; logout appends a revocation event rather than editing an earlier record. The record contains the token as lowercase hexadecimal text so machine code can compare it directly. On logout the server calls `fsync(2)` after appending. Log creation requests mode 0600.

| Offset | Size | Field |
| ---: | ---: | --- |
| 0 | 4 | ASCII magic `LBAT` |
| 4 | 1 | Format version, currently 1 |
| 5 | 1 | Event: 1 issued, 2 revoked |
| 6 | 2 | Reserved, zero |
| 8 | 32 | Bearer token as lowercase hexadecimal |

The token is stored in plaintext in the log. Anyone who can read the log can impersonate the active session. Keep the key and log private. This demo has no TLS, rate limiting, password login, expiry policy, or multi-user support. Password storage is intentionally out of scope; a future password flow would require a carefully reviewed password-hashing implementation compatible with the no-library constraint.

## Machine-code behavior

`src/auth.bits` checks the method and path for login/logout, compares the login body with the key read at startup, generates and encodes the token, appends issue records, and writes the JSON response. `src/auth-validate.bits` scans the bounded request buffer for the bearer header, reads and validates the final log record, and dispatches the protected response or logout append. Its relative branches target the shared 401 response path or shared response writer in `src/core.bits`.
