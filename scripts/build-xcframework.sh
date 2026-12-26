#!/usr/bin/env bash
# Build both archives from one lockfile on Linux; pack them with Xcode on macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

build() {
    export IPHONEOS_DEPLOYMENT_TARGET=26.0
    export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"
    export CARGO_NET_GIT_FETCH_WITH_CLI=true
    cargo metadata --format-version 1 --locked --no-deps >/dev/null
    mkdir -p .build/archives
    for target in aarch64-apple-ios-sim aarch64-apple-ios; do
        cargo build --locked --release --target "$target" -p mermaid-kit
        gzip -n -4 -c "$CARGO_TARGET_DIR/$target/release/libmermaid_kit.a" >".build/archives/$target.a.gz"
    done
    (cd .build/archives && sha256sum aarch64-apple-ios{,-sim}.a.gz >SHA256SUMS)
}

pack() {
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
    (cd .build/archives && shasum -c SHA256SUMS)
    local tmp args=() target lib platform
    tmp=$(mktemp -d "$PWD/.build/pack.XXXXXX")
    for target in aarch64-apple-ios-sim aarch64-apple-ios; do
        mkdir "$tmp/$target"
        lib="$tmp/$target/libMermaidCore.a"
        gzip -dc ".build/archives/$target.a.gz" >"$tmp/$target/original.a"
        # Removing local symbols can invalidate relocations. Strip debug info only.
        # Do not stamp the symbol table with the packager's uid, gid or time.
        ZERO_AR_DATE=1 xcrun strip -S -o "$lib" "$tmp/$target/original.a"
        test "$(wc -c <"$lib")" -lt 104857600
        test "$(xcrun lipo -archs "$lib")" = arm64
        xcrun nm -gjU "$lib" >"$tmp/$target/exports"
        test "$(grep -cxE '_mermaid_kit_(svg|code_parts)' "$tmp/$target/exports")" = 2
        args+=(-library "$lib" -headers "$PWD/bridge/include")
    done
    xcrun xcodebuild -create-xcframework "${args[@]}" -output "$tmp/MermaidCore.xcframework"
    for platform in ios-arm64 ios-arm64-simulator; do
        lib="$tmp/MermaidCore.xcframework/$platform/libMermaidCore.a"
        test -s "$lib"
        cmp bridge/include/MermaidCore/MermaidCore.h "$(dirname "$lib")/Headers/MermaidCore/MermaidCore.h"
        cmp bridge/include/MermaidCore/module.modulemap "$(dirname "$lib")/Headers/MermaidCore/module.modulemap"
        shasum -a 256 "$lib"
    done
    if [[ -e MermaidCore.xcframework ]]; then
        mv MermaidCore.xcframework "$tmp/previous.xcframework"
        echo "Previous package kept in $tmp/previous.xcframework"
    fi
    mv "$tmp/MermaidCore.xcframework" .
    bash scripts/check-archives.sh
}

case "${1:-}" in
    build) build ;;
    pack) pack ;;
    *) echo "usage: $0 build | pack" >&2; exit 2 ;;
esac
