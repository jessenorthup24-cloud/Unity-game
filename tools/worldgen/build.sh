#!/bin/bash
# Compiles the world baker with the .NET SDK's C# compiler (no NuGet needed).
set -e
cd "$(dirname "$0")"
OUT=${1:-bin}
DOTNET=$(command -v dotnet)
ROOT=${DOTNET_ROOT:-$(dirname "$(readlink -f "$DOTNET")")}
SDK="$ROOT/sdk/$(dotnet --version)"
REF=$(ls -d "$ROOT"/packs/Microsoft.NETCore.App.Ref/*/ref/net*/ | sort -V | tail -1)
mkdir -p "$OUT"
REFS=()
for f in "$REF"*.dll; do REFS+=("-r:$f"); done
dotnet "$SDK/Roslyn/bincore/csc.dll" -nologo -langversion:9 -optimize+ -nowarn:CS0219,CS0168,CS0414,CS0649,CS0169,CS0162 \
  -target:exe -out:"$OUT/worldgen.dll" "${REFS[@]}" src/*.cs
cat > "$OUT/worldgen.runtimeconfig.json" <<'JSON'
{"runtimeOptions":{"tfm":"net8.0","rollForward":"LatestMajor","framework":{"name":"Microsoft.NETCore.App","version":"8.0.0"}}}
JSON
echo "built $OUT/worldgen.dll"
