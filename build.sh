#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
output=dist/laravel-bin
temporary="$output.tmp.$$"
trap 'rm -f "$temporary"' EXIT
: > "$temporary"
while IFS= read -r bits || [[ -n "$bits" ]]; do
  [[ "$bits" =~ ^[01]{8}$ ]] || { printf 'invalid binary byte: %s\n' "$bits" >&2; exit 1; }
  printf "\\$(printf '%03o' "$((2#$bits))")" >> "$temporary"
done < <(cat src/elf.bits src/core.bits src/auth.bits src/auth-validate.bits src/data.bits src/auth-data.bits src/page-route.bits src/page-data.bits)
chmod 755 "$temporary"
mv -f "$temporary" "$output"
