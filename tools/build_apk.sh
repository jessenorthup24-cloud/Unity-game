#!/bin/bash
# Full Android build: bake the island, turn it into Godot resources, export and sign the APK.
# Usage: tools/build_apk.sh <build-number> [output.apk]     (env GODOT = path to the Godot 4.5 editor)
# Signing: env KEYSTORE_FILE and KEYSTORE_PASS (see tools/signing_key.sh); nothing secret lives in this repo.
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD=${1:-1}
OUT=${2:-build/Backroads.apk}
GODOT=${GODOT:-godot}
SIGNER=${SIGNER:-tools/uber-apk-signer.jar}
if [ -z "${KEYSTORE_FILE:-}" ] || [ ! -f "$KEYSTORE_FILE" ] || [ -z "${KEYSTORE_PASS:-}" ]; then
  echo "Signing key not available: set KEYSTORE_FILE and KEYSTORE_PASS (tools/signing_key.sh unpack gives both)." >&2
  exit 1
fi

echo "$BUILD" > build.txt
sed -i "s/^version\/code=.*/version\/code=$BUILD/; s/^version\/name=.*/version\/name=\"1.0.$BUILD\"/" export_presets.cfg

echo "== baking the island"
tools/worldgen/build.sh "$PWD/.bake/bin"
dotnet .bake/bin/worldgen.dll .bake

echo "== building Godot resources"
"$GODOT" --headless --path . --import || true
"$GODOT" --headless --path . --script res://tools/build_world.gd
"$GODOT" --headless --path . --import || true

echo "== exporting"
mkdir -p build
rm -f build/unsigned.apk
"$GODOT" --headless --path . --export-release "Android" build/unsigned.apk
test -f build/unsigned.apk

echo "== signing"
[ -f "$SIGNER" ] || curl -sL -o "$SIGNER" https://github.com/patrickfav/uber-apk-signer/releases/download/v1.3.0/uber-apk-signer-1.3.0.jar
rm -rf build/signed
java -jar "$SIGNER" -a build/unsigned.apk --ks "$KEYSTORE_FILE" --ksAlias "${KEY_ALIAS:-backroads}" \
  --ksPass "$KEYSTORE_PASS" --ksKeyPass "$KEYSTORE_PASS" -o build/signed
mv build/signed/*.apk "$OUT"
ls -la "$OUT"
