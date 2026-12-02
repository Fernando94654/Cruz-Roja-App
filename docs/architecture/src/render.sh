#!/usr/bin/env bash
# Renders the diagrams to ../png with the official D2 Docker image: bash render.sh [name.d2 ...]
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p ../png
files=("$@")
[ ${#files[@]} -eq 0 ] && files=([0-9]*.d2)
for f in "${files[@]}"; do
  docker run --rm -u "$(id -u):$(id -g)" -v "$PWD/..:/home/debian/src" -w /home/debian/src/src d2lang/d2 \
    "$f" "../png/${f%.d2}.png"
done
