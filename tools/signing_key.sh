#!/bin/bash
# Release signing key. The repo is public, so the keystore never sits here as a plain file: it lives in
# signing_key.bin, encrypted with the ASSETS_KEY secret (the same secret as private_assets.bin).
# The keystore and its random password are made once, inside the GitHub build, and never printed.
#   tools/signing_key.sh make     new keystore + password  ->  signing_key.bin   (refuses if it already exists)
#   tools/signing_key.sh unpack   signing_key.bin  ->  .signing/backroads.keystore + .signing/password
# build_apk.sh reads KEYSTORE_FILE and KEYSTORE_PASS from the environment.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${ASSETS_KEY:-}" ]; then
  echo "ASSETS_KEY is not set (add it as a repository secret)." >&2
  exit 1
fi
umask 077
case "${1:-}" in
  make)
    if [ -f signing_key.bin ]; then
      echo "signing_key.bin already exists. Replacing it would change the signing key and break updates." >&2
      exit 1
    fi
    rm -rf .signing && mkdir -p .signing
    KS_PW=$(openssl rand -hex 32)
    export KS_PW
    keytool -genkeypair -noprompt -storetype PKCS12 -keystore .signing/backroads.keystore -alias backroads \
      -keyalg RSA -keysize 4096 -validity 36500 -dname "CN=Backroads, O=GoatlagGames" \
      -storepass:env KS_PW -keypass:env KS_PW >/dev/null
    printf '%s' "$KS_PW" > .signing/password
    tar -C .signing -czf - backroads.keystore password \
      | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:ASSETS_KEY -out signing_key.bin
    echo "made signing_key.bin" ;;
  unpack)
    if [ ! -f signing_key.bin ]; then
      echo "signing_key.bin is missing. Run 'tools/signing_key.sh make' once (the GitHub build does this)." >&2
      exit 1
    fi
    rm -rf .signing && mkdir -p .signing
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:ASSETS_KEY -in signing_key.bin | tar -C .signing -xzf -
    echo "unpacked the signing key to .signing/" ;;
  *) echo "usage: $0 make|unpack" >&2; exit 2 ;;
esac
