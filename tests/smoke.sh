#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./build.sh
./scripts/init-auth.sh >/dev/null
test_work=$(mktemp -d)
mkdir -p "$test_work/config" "$test_work/data"
cp config/auth.key "$test_work/config/auth.key"
cp dist/laravel-bin "$test_work/barevel"
: > "$test_work/data/auth.log"
cd "$test_work"
start_server() {
  ./barevel &
  server_pid=$!
  curl --silent --show-error --fail --max-time 3 \
    --retry 10 --retry-connrefused --retry-delay 0 --retry-max-time 4 \
    http://127.0.0.1:18080/api/health >/dev/null
}
stop_server() {
  kill "$server_pid" 2>/dev/null || true
  wait "$server_pid" 2>/dev/null || true
}
cleanup() {
  stop_server
  rm -rf "$test_work"
}
trap cleanup EXIT INT TERM
start_server
health=$(curl --silent --show-error --fail --max-time 3 -i http://127.0.0.1:18080/api/health)
printf '%s\n' "$health" | grep -q '^HTTP/1.1 200 OK'
printf '%s\n' "$health" | grep -q '^Content-Type: application/json'
printf '%s\n' "$health" | grep -q '\{"status":"ok","version":"1.0.0"\}'
users=$(curl --silent --show-error --fail --max-time 3 http://127.0.0.1:18080/api/users)
printf '%s\n' "$users" | grep -q '"name":"Ada"'
login_bad=$(curl --silent --show-error --max-time 3 -i -X POST \
  --data-binary 'wrong-key' http://127.0.0.1:18080/api/login)
printf '%s\n' "$login_bad" | grep -q '^HTTP/1.1 401 Unauthorized'
unauth=$(curl --silent --show-error --max-time 3 -i http://127.0.0.1:18080/api/user)
printf '%s\n' "$unauth" | grep -q '^HTTP/1.1 401 Unauthorized'
login=$(curl --silent --show-error --fail --max-time 3 -i \
  -H 'Content-Type: application/octet-stream' \
  --data-binary @config/auth.key http://127.0.0.1:18080/api/login)
printf '%s\n' "$login" | grep -q '^HTTP/1.1 200 OK'
token=$(printf '%s\n' "$login" | sed -n 's/.*"token":"\([0-9a-f]\{32\}\)".*/\1/p')
[ "${#token}" -eq 32 ]
log_size=$(wc -c < data/auth.log)
[ "$log_size" -eq 40 ]
protected=$(curl --silent --show-error --fail --max-time 3 -i \
  -H "Authorization: Bearer $token" http://127.0.0.1:18080/api/user)
printf '%s\n' "$protected" | grep -q '^HTTP/1.1 200 OK'
printf '%s\n' "$protected" | grep -q '"name":"Demo"'
invalid=$(curl --silent --show-error --max-time 3 -i \
  -H 'Authorization: Bearer 00000000000000000000000000000000' \
  http://127.0.0.1:18080/api/user)
printf '%s\n' "$invalid" | grep -q '^HTTP/1.1 401 Unauthorized'
stop_server
start_server
persisted=$(curl --silent --show-error --fail --max-time 3 -i \
  -H "Authorization: Bearer $token" http://127.0.0.1:18080/api/user)
printf '%s\n' "$persisted" | grep -q '^HTTP/1.1 200 OK'
logout=$(curl --silent --show-error --fail --max-time 3 -i -X POST \
  -H "Authorization: Bearer $token" http://127.0.0.1:18080/api/logout)
printf '%s\n' "$logout" | grep -q '^HTTP/1.1 200 OK'
log_size=$(wc -c < data/auth.log)
[ "$log_size" -eq 80 ]
revoked=$(curl --silent --show-error --max-time 3 -i \
  -H "Authorization: Bearer $token" http://127.0.0.1:18080/api/user)
printf '%s\n' "$revoked" | grep -q '^HTTP/1.1 401 Unauthorized'
printf '%s\n' 'Authentication smoke checks passed'
