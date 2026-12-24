#!/bin/bash
# Builds the zip readers download. It comes from Git, never from the folder, so a local key cannot get in.
# Usage: dev/release.sh [commit or tag] ; writes dev/salida/tapadura.koplugin.zip
set -e
cd "$(dirname "$0")/.."; mkdir -p dev/salida
git archive --format=zip --prefix=tapadura.koplugin/ -o dev/salida/tapadura.koplugin.zip "${1:-HEAD}" \
    _meta.lua main.lua tapadura icons tapadura_config.example.lua LICENSE README.md README.es.md
echo "dev/salida/tapadura.koplugin.zip"
