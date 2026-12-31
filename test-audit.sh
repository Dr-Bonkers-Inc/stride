#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out=build/audit
mkdir -p "$out"
flags=(-swift-version 5 -O -whole-module-optimization -target "$(uname -m)-apple-macosx14.0")
swiftc "${flags[@]}" Sources/Models.swift Sources/Engine.swift Tests/Audit/Simulator.swift -o "$out/simulate"
swiftc "${flags[@]}" Sources/Models.swift Sources/Engine.swift Tests/Audit/Probes.swift -o "$out/probes"
"$out/simulate" > "$out/smooth.json"
"$out/simulate" --precise > "$out/precise.json"
"$out/probes" > "$out/probes.json"
python3 -B Tests/Audit/check.py "$out"
