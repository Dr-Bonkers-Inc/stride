#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/checks build/previews
src=()
for f in Sources/*.swift; do
    if [[ "$f" != Sources/main.swift ]]; then src+=("$f"); fi
done
for item in StudioTests Render; do
    swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "${src[@]}" "Tests/$item.swift" -o "build/checks/$item"
    "build/checks/$item" build/previews
done
