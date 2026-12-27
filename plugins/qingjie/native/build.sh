#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
app="$out/轻截.app"
mkdir -p "$out/cache" "$out/AppIcon.iconset" "$app/Contents/MacOS" "$app/Contents/Resources"
flags=(-module-cache-path "$out/cache" -target "$(uname -m)-apple-macosx14.0" -swift-version 5)
binary="$app/Contents/MacOS/QingJie"
if [[ ${UNIVERSAL:-0} == 1 ]]; then
    for arch in arm64 x86_64; do
        swiftc -module-cache-path "$out/cache" -target "$arch-apple-macosx14.0" -swift-version 5 -O Sources/*.swift -o "$out/QingJie-$arch"
    done
    lipo -create "$out/QingJie-arm64" "$out/QingJie-x86_64" -output "$binary"
else
    swiftc "${flags[@]}" -O Sources/*.swift -o "$binary"
fi
swiftc "${flags[@]}" Sources/Canvas.swift Sources/Demo.swift Icon.swift -o "$out/makeicon"
"$out/makeicon" "$out/AppIcon.iconset"
iconutil -c icns "$out/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
