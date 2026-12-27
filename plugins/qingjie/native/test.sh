#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
mkdir -p "$out/cache"
swiftc -module-cache-path "$out/cache" -swift-version 5 -D TESTS Sources/*.swift Tests/*.swift -o "$out/QingJieTests"
"$out/QingJieTests" "$out"
