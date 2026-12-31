#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-build}"
app="$out/Stride.app"
mkdir -p "$out"
scratch="$(mktemp -d "$out/.stride-build.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
stage="$scratch/Stride.app"
mkdir -p "$stage/Contents/MacOS"
cp Info.plist "$stage/Contents/"
mkdir -p "$stage/Contents/Resources"
cp LICENSE "$stage/Contents/Resources/LICENSE"
swift Icon.swift "$scratch/Stride.iconset"
iconutil -c icns "$scratch/Stride.iconset" -o "$stage/Contents/Resources/Stride.icns"
archs=()
case "${ARCHS:-native}" in
    native) archs=("$(uname -m)") ;;
    universal) archs=(arm64 x86_64) ;;
    *) echo 'Set ARCHS to native or universal.' >&2; exit 2 ;;
esac
binaries=()
for arch in "${archs[@]}"; do
    swiftc -swift-version 5 -O -whole-module-optimization -module-name Stride \
        -file-prefix-map "$PWD=." -target "$arch-apple-macosx14.0" \
        Sources/*.swift -o "$scratch/Stride-$arch"
    binaries+=("$scratch/Stride-$arch")
done
lipo -create "${binaries[@]}" -output "$stage/Contents/MacOS/Stride"
codesign --force --sign - --identifier local.stride.displaylinks "$stage"
codesign --verify --strict --all-architectures --verbose "$stage"
if [[ -e "$app" || -L "$app" ]]; then
    if [[ -L "$app" || ! -f "$app/Contents/Info.plist" || "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" != local.stride.displaylinks ]]; then
        echo "Refusing to overwrite an unrelated app at $app" >&2
        exit 1
    fi
    mv "$app" "$scratch/Previous.app"
fi
if ! mv "$stage" "$app"; then
    if [[ -d "$scratch/Previous.app" ]]; then mv "$scratch/Previous.app" "$app"; fi
    exit 1
fi
echo "Built $app ($(lipo -archs "$app/Contents/MacOS/Stride"))"
