# laravel bin technical notes

## Implemented milestone

`core/` contains the ELF header, HTTP server, authentication code, shared responses, and router dispatcher. `apps/hello/` contains the app route table and its controller, model, and view sections. Each byte is represented by one line of eight literal binary digits. `build.sh` validates and combines these sections into one executable; there are no assembly source files or compiler/assembler steps.

The ELF is `ET_EXEC`, `EM_X86_64`, with entry point `0x400078`. One `PT_LOAD` maps the file at `0x400000` with read and execute permissions. The ELF header occupies file offsets 0–63, the program header offsets 64–119, and the main instruction stream begins at offset 120. The 878-byte original data region contains static API responses, paths, and login response fragments. The page-route trampoline and HTML response are appended after that region to preserve the existing code and data addresses. Linux supplies the process stack; the server reserves 8192 bytes below its initial stack pointer. It reads a maximum of 4096 request bytes and uses additional stack space for the bootstrap key, random token, and log record.

## Register convention

The code uses the Linux x86-64 syscall ABI: syscall number in `rax`, arguments in `rdi`, `rsi`, `rdx`, and `r10`, and return value in `rax`.

| Register | Use |
| --- | --- |
| `r12` | Listening socket descriptor |
| `r13` | Accepted client descriptor |
| `r14d` | Request byte count |
| `r15d` | Request body length; auth routines reuse `r15` for the auth-log descriptor after extracting the token pointer |
| `rbx` | Parsed request body pointer, then bearer-token pointer in the validator |
| `r8d` | Auth validator mode: 0 protected user request, 1 logout |
| `rsp` | Request buffer at `[rsp, rsp+4095]`; key at `[rsp+4096]`; temporary token and 40-byte auth record in the upper reserved stack area |

Controllers return a response pointer in `rsi` and byte length in `rdx`, then jump to the common writer in `core/server.bits`. Auth login writes its response in three chunks: static prefix, generated token, and static suffix.

## Auth syscall and record behavior

The binary uses `openat(2)` to read `config/auth.key`, append to `data/auth.log`, or seek/read its last record. It uses `getrandom(2)` for token entropy, `lseek(2)` for the final fixed-size record, `fsync(2)` on logout, and `close(2)` for descriptors. The log has 40-byte records: `LBAT`, version byte, event byte, two zero reserved bytes, and 32 ASCII hexadecimal token bytes. The final event controls the single active session.

## Implemented and missing features

The current binary implements a table-driven exact method/path router for `/`, `/middleware`, `/api/health`, `/api/users`, `/api/user`, `/api/login`, and `/api/logout`. The middleware example scans the request for `X-Demo: pass`; without it the route returns `403`. It has no route parameters, route groups, named routes, controller system, `.env.bin`, or template substitution system. Route records and the dispatcher are literal bit strings. The HTTP reader performs one bounded read and does not robustly handle partial reads, writes, or socket errors.

## Binary MVC and module composition

The route table maps exact method/path prefixes to either core handlers or controller offsets in `apps/hello/controllers.bits`. The app includes:

| Section | Current role |
| --- | --- |
| `routes.bits` | Binary method/path records and controller targets |
| `controllers.bits` | Root-page, user-list, and middleware handlers |
| `models.bits` | The pre-serialized user collection response |
| `views.bits` | Static HTML pages and the middleware rejection response |

Controllers use a small response ABI: return the response pointer in `rsi` and byte length in `rdx`, then jump to the core response writer. The user-list controller returns the app's serialized model response; the page controllers return bytes from the view section. Auth routes continue to use shared core handlers.

`build.sh` combines the core and sample app sections into one runnable ELF. The current composition has a fixed layout and absolute handler/data addresses, so it supports this sample app but is not yet a general linker for arbitrary app modules. App authors still write the app sections as literal binary; the core provides the reusable server, router, and response writer. No Composer or PHP source is involved.

## Verification record

`readelf` reports an x86-64 `ET_EXEC` ELF with one RX `PT_LOAD`, no dynamic section, and no interpreter. The router, page handlers, and middleware gate use literal machine-code bytes. The table-driven router has been rebuilt and deployed, but its route set has not been smoke-tested after this refactor. `tests/smoke.sh` covers login, invalid credentials, protected access, persistence across restart, logout, and revocation on an unrestricted Linux x86-64 host. Performance and memory targets have not been measured.
