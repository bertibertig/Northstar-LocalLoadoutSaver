#!/usr/bin/env bash
# Baut dist/LocalLoadoutSaver-<version>.zip aus dem Mod-Ordner.
# Die Version kommt aus LocalLoadoutSaver/mod.json.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(python3 -c 'import json;print(json.load(open("LocalLoadoutSaver/mod.json"))["Version"])')
mkdir -p dist
out="dist/LocalLoadoutSaver-${version}.zip"
rm -f "$out"
zip -qr "$out" LocalLoadoutSaver
echo "$out"
