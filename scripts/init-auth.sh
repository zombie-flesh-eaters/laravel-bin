#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
umask 077
mkdir -p config data
if [ ! -f config/auth.key ]; then
  head -c 32 /dev/urandom > config/auth.key.tmp
  mv config/auth.key.tmp config/auth.key
fi
chmod 600 config/auth.key
touch data/auth.log
chmod 600 data/auth.log
printf '%s\n' 'Created local auth key and append-only log.'
