# laravel bin technical notes

## Implemented milestone

`src/elf.bits` contains the literal ELF64 and program headers. `src/core.bits`, `src/auth.bits`, and `src/auth-validate.bits` contain the main executable instructions; `src/data.bits` and `src/auth-data.bits` contain static responses and referenced strings. `src/page-route.bits` contains the root-page route trampoline and header-gated middleware example, while `src/page-data.bits` contains their static HTML and error responses. Each byte is represented by one line of eight literal binary digits. The Bash build script only converts these bit strings into bytes; there are no assembly source files or compiler/assembler steps.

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

Controllers return a response pointer in `rsi` and byte length in `rdx`, then jump to the common writer in `src/core.bits`. Auth login writes its response in three chunks: static prefix, generated token, and static suffix.

## Auth syscall and record behavior

The binary uses `openat(2)` to read `config/auth.key`, append to `data/auth.log`, or seek/read its last record. It uses `getrandom(2)` for token entropy, `lseek(2)` for the final fixed-size record, `fsync(2)` on logout, and `close(2)` for descriptors. The log has 40-byte records: `LBAT`, version byte, event byte, two zero reserved bytes, and 32 ASCII hexadecimal token bytes. The final event controls the single active session.

## Implemented and missing features

The current binary implements a static HTML page at `/`, a header-gated middleware example at `/middleware`, health and users routes, bootstrap-key login, bearer-token validation on `/api/user`, and logout. The middleware example scans the request for `X-Demo: pass`; without it the route returns `403`. It has no configurable port, `.env.bin`, binary route table, controller offset table, general middleware chain, or template substitution system. Request and method comparisons are hand-encoded in the instruction stream. The HTTP reader performs one bounded read and does not robustly handle partial reads, writes, or socket errors.

## Verification record

`readelf` reports an x86-64 `ET_EXEC` ELF with one RX `PT_LOAD`, no dynamic section, and no interpreter. The main instruction stream and page-route trampoline use literal machine-code bytes. The root page, health route, and both middleware outcomes have been checked live; the auth flow and resource/throughput measurements have not. `tests/smoke.sh` covers login, invalid credentials, protected access, persistence across restart, logout, and revocation on an unrestricted Linux x86-64 host. Performance and memory targets have not been measured.
