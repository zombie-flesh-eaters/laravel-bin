# laravel bin

laravel bin is an experimental Linux x86-64 native executable built from literal machine-code bit strings. It binds to `0.0.0.0:18080`, handles one request at a time, reads at most 4096 bytes per request, and closes each connection.

> **A friendly warning:** This is a joke, not Laravel. It is still real machine code that opens a network port. Maybe don't run it unless you know why you're running it—and definitely don't expect Composer to rescue you.

| Request | Response |
| --- | --- |
| `GET /` | `200` static HTML “Hello, world!” page |
| `GET /middleware` | Demo gate returns `403` unless `X-Demo: pass` is present, then serves a `200` HTML page |
| `GET /api/health` | `200` JSON status and version |
| `GET /api/users` | `200` static JSON user collection |
| `POST /api/login` | Compares the raw 32-byte body with `config/auth.key`, returns a random bearer token, and appends an issue event |
| `GET /api/user` | `200` demo user for the currently active bearer token; otherwise `401` |
| `POST /api/logout` | Appends a revocation event and returns `200` for the active token |
| Other requests | `404` JSON response |

## Binary MVC build

`./build.sh` combines the reusable `core/` sections with `apps/hello/` into one ELF. The app contains binary route records, controllers, model data, and views; routes dispatch to controller offsets or shared core handlers. The user-list controller returns its serialized model response, while page controllers return static view bytes. The linker currently uses a fixed section layout, so arbitrary app modules, route parameters, dynamic templates, and multi-user authentication are not supported yet. See [docs/design.md](docs/design.md) for the section layout and controller interface.

## Build and run

```sh
./build.sh
./dist/laravel-bin
```

In another terminal, check the API:

```sh
curl -i http://127.0.0.1:18080/api/health
curl -i http://127.0.0.1:18080/api/users
curl -i http://127.0.0.1:18080/
curl -i http://127.0.0.1:18080/middleware
curl -i -H 'X-Demo: pass' http://127.0.0.1:18080/middleware
```

To use Docker Compose:

```sh
./scripts/init-auth.sh
docker compose up -d
```

Compose publishes container port 18080 on host port 18081 on all interfaces by default, so the page is available at `http://10.10.20.21:18081/` from a machine that can reach that host. Set `LARAVEL_BIN_PORT` to choose another host port or `LARAVEL_BIN_BIND` to limit which host interface accepts connections (for example, `127.0.0.1`). The container stores token events in the mounted `data/auth.log` file. Try the auth flow:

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

The executable is a static x86-64 `ET_EXEC` with one `PT_LOAD` segment and no interpreter. The auth flow and resource/throughput measurements have not been live-tested in this managed environment. Run `tests/smoke.sh` on an unrestricted Linux x86-64 host.
