#!/usr/bin/env bash
# Check that a clean Linux build yields exactly the committed iOS archives,
# including the symbol table. Run on macOS with the build's .build/archives.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
(cd .build/archives && shasum -c SHA256SUMS)
tmp=$(mktemp -d .build/verify.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
for target in aarch64-apple-ios-sim aarch64-apple-ios; do
    platform=ios-arm64
    if [[ $target == *-sim ]]; then platform+=-simulator; fi
    # Xcode combines binary packages under one include directory. A map at
    # the root would replace another package's module definition.
    headers="MermaidCore.xcframework/$platform/Headers"
    if [[ -e "$headers/module.modulemap" ]]; then
        echo "error: $platform exports a top-level module.modulemap" >&2
        exit 1
    fi
    for file in MermaidCore.h module.modulemap; do
        cmp "bridge/include/MermaidCore/$file" "$headers/MermaidCore/$file"
    done
    gzip -dc ".build/archives/$target.a.gz" >"$tmp/original.a"
    ZERO_AR_DATE=1 xcrun strip -S -o "$tmp/libMermaidCore.a" "$tmp/original.a"
    cmp "$tmp/libMermaidCore.a" "MermaidCore.xcframework/$platform/libMermaidCore.a"
    shasum -a 256 "MermaidCore.xcframework/$platform/libMermaidCore.a"
done
