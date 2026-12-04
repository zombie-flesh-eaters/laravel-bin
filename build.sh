#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
output=dist/laravel-bin
temporary="$output.tmp.$$"
trap 'rm -f "$temporary"' EXIT
: > "$temporary"
app=apps/hello
sections=(
  core/elf.bits
  core/server.bits
  core/auth.bits
  core/auth-validate.bits
  core/health-response.bits
  "$app/models.bits"
  core/other-responses.bits
  core/auth-data.bits
  "$app/controllers.bits"
  "$app/views.bits"
  core/router.bits
  "$app/routes.bits"
)
for section in "${sections[@]}"; do
  [[ -f "$section" ]] || { printf 'missing binary section: %s\n' "$section" >&2; exit 1; }
  while IFS= read -r bits || [[ -n "$bits" ]]; do
    [[ "$bits" =~ ^[01]{8}$ ]] || { printf 'invalid binary byte in %s: %s\n' "$section" "$bits" >&2; exit 1; }
    printf "\\$(printf '%03o' "$((2#$bits))")" >> "$temporary"
  done < "$section"
done
chmod 755 "$temporary"
mv -f "$temporary" "$output"
