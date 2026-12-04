# laravel bin

laravel bin is an experimental Linux x86-64 native executable built from literal machine-code bit strings. It binds to `0.0.0.0:18080`, handles one request at a time, reads at most 4096 bytes per request, and closes each connection.

| Request | Response |
| --- | --- |
| `GET /api/health` | `200` JSON status and version |
| `GET /api/users` | `200` static JSON user collection |
| `POST /api/login` | Compares the raw 32-byte body with `config/auth.key`, returns a random bearer token, and appends an issue event |
| `GET /api/user` | `200` demo user for the currently active bearer token; otherwise `401` |
| `POST /api/logout` | Appends a revocation event and returns `200` for the active token |
| Other requests | `404` JSON response |

This remains a narrow proof of concept rather than the complete Laravel-inspired framework. It has no CLI, configurable port, binary route table, template engine, or multi-user/password authentication. Request matching and response dispatch are encoded in the machine-code stream.

## Build and run

```sh
./build.sh
./dist/laravel-bin
```

In another terminal, check the API:

```sh
curl -i http://127.0.0.1:18080/api/health
curl -i http://127.0.0.1:18080/api/users
```

To use Docker Compose:

```sh
./scripts/init-auth.sh
docker compose up -d
```

Compose publishes container port 18080 on host loopback port 18081 by default. Set `LARAVEL_BIN_PORT` to choose another host port. The container stores token events in the mounted `data/auth.log` file. Try the auth flow:

```sh
curl -i -H 'Content-Type: application/octet-stream' \
  --data-binary @config/auth.key http://127.0.0.1:18081/api/login
curl -i -H 'Authorization: Bearer TOKEN_FROM_LOGIN' \
  http://127.0.0.1:18081/api/user
curl -i -X POST -H 'Authorization: Bearer TOKEN_FROM_LOGIN' \
  http://127.0.0.1:18081/api/logout
```

The Bash build utility only converts byte-aligned binary text into bytes. The ELF and program headers, executable instructions, and response bytes are literal bit strings. It does not compile or assemble instructions, resolve symbols, or invoke a linker. The executable has no dynamic interpreter or runtime library dependency.

See [docs/auth.md](docs/auth.md) for the bearer-token flow and binary log format, and [docs/design.md](docs/design.md) for the memory map, register convention, ELF layout, and syscalls.

## Limits

The server accepts one bounded read per connection, handles one connection at a time, and does not handle partial reads/writes or socket errors robustly. It has no TLS, graceful shutdown handler, rate limiting, or production authentication controls. See `tests/smoke.sh` for Linux x86-64 route and auth checks; it uses temporary auth files and leaves the app log untouched.

## Verification

The ELF is 2260 bytes. `readelf` reports one `ET_EXEC` x86-64 `PT_LOAD` segment and no interpreter. The auth code and response data were inspected with `objdump`. This managed shell denies `socket()` with `EPERM`; the executable now detects that startup failure and exits with status 1. `strace` is unavailable, and Docker denied replacing the pre-existing container because access to its daemon socket is restricted. The old container still serves the health route, but the updated auth flow and resource/throughput measurements remain unverified here. Run `tests/smoke.sh` on an unrestricted Linux x86-64 host.
