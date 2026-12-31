#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/checks
flags=(-swift-version 5 -O -whole-module-optimization -target "$(uname -m)-apple-macosx14.0")
for name in EngineTest CornerTest SafetyTest GeometrySweep; do
  swiftc "${flags[@]}" Sources/Models.swift Sources/Engine.swift "Tests/$name.swift" -o "build/checks/$name"
  "build/checks/$name" --strict
done
./test-audit.sh
