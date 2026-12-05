#!/bin/bash
# Licensed assets (vehicle models, riders, garage icons, vehicle sounds, the low-poly world pack
# baked by tools/blender/export_pack.py, the animated animals) are not allowed to be
# shared as files, and this repo is public. They live in private_assets.bin, encrypted with the
# ASSETS_KEY secret (GitHub: Settings > Secrets and variables > Actions).
#   tools/private_assets.sh pack     vehicles/ sfx/ packs/ animals/  ->  private_assets.bin
#   tools/private_assets.sh unpack   private_assets.bin  ->  vehicles/ sfx/ packs/ animals/
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${ASSETS_KEY:-}" ]; then
  echo "ASSETS_KEY is not set (add it as a repository secret)." >&2
  exit 1
fi
case "${1:-}" in
  pack)
    tar -czf - vehicles/*.glb vehicles/icons/*.png sfx/*.ogg packs/pack.bin packs/pack.json animals/*.glb \
      | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:ASSETS_KEY -out private_assets.bin
    ls -la private_assets.bin ;;
  unpack)
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:ASSETS_KEY -in private_assets.bin | tar -xzf -
    echo "unpacked $(ls vehicles/*.glb | wc -l) models, $(ls sfx/*.ogg | wc -l) sounds, $(ls animals/*.glb 2>/dev/null | wc -l) animals, pack: $(ls packs/pack.bin 2>/dev/null | wc -l)" ;;
  *) echo "usage: $0 pack|unpack" >&2; exit 2 ;;
esac
