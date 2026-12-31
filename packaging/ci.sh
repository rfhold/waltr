#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

fail() {
    echo "$*" >&2
    exit 1
}

[[ $# == 1 && $1 == "${BUILD_PLATFORM:?}" ]] || fail 'expected just ci BUILD_PLATFORM'
case $1 in
    android) suffix=apk; mode=0644 ;;
    appimage) suffix=AppImage; mode=0755 ;;
    *) fail "unsupported platform: $1" ;;
esac
[[ ${BUILD_OUTPUT_DIR:?} == /* && -d $BUILD_OUTPUT_DIR ]] || fail 'expected absolute output directory'
[[ ${BUILD_REVISION:?} =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || fail 'expected full commit ID'
[[ ${BUILD_VERSION:?} =~ ^(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)-rc\.([1-9][0-9]{0,3})$ ]] ||
    fail 'expected MAJOR.MINOR.PATCH-rc.N'
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]} rc=${BASH_REMATCH[4]}
[[ ${BUILD_NUMBER:?} == "$rc" ]] || fail 'build number must match release candidate'
code=$((((major * 100 + minor) * 100 + patch) * 10000 + rc))
[[ $1 != android || $code -le 2100000000 ]] || fail 'Android version code exceeds 2100000000'
output="$BUILD_OUTPUT_DIR/waltr-$1-$BUILD_VERSION-$BUILD_NUMBER.$suffix"
[[ ! -e $output && ! -L $output ]] || fail 'output already exists'

export WALTR_APP_REVISION="${BUILD_REVISION:0:40}"
export CARGO_TARGET_DIR="$PWD/target" GRADLE_USER_HOME="$PWD/target/gradle"
mkdir -p "$CARGO_TARGET_DIR/cargo"
if [[ -n ${WALTR_CARGO_CONFIG:-} ]]; then
    cp "$WALTR_CARGO_CONFIG" "$CARGO_TARGET_DIR/cargo/config.toml"
fi
export CARGO_HOME="$CARGO_TARGET_DIR/cargo"
work=$(mktemp -d "$CARGO_TARGET_DIR/.ci.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
config="$work/config.json"
jq -n --arg version "$BUILD_VERSION" --argjson code "$code" --arg platform "$1" \
    '{version: $version} | if $platform == "android" then .bundle.android.versionCode = $code else . end' > "$config"

cd crates/waltr-app
pnpm install --frozen-lockfile --store-dir "$CARGO_TARGET_DIR/pnpm"
if [[ $1 == android ]]; then
    cargo tauri android build --apk --config "$config"
    files=(gen/android/app/build/outputs/apk/universal/release/*-universal-release-unsigned.apk)
else
    bundle="$CARGO_TARGET_DIR/x86_64-unknown-linux-gnu/release/bundle/appimage"
    rm -f -- "$bundle"/*.AppImage
    export APPIMAGE_EXTRACT_AND_RUN=1
    cargo tauri build --target x86_64-unknown-linux-gnu --bundles appimage --config "$config"
    files=("$bundle"/*.AppImage)
fi
[[ ${#files[@]} == 1 && -f ${files[0]} && -s ${files[0]} && ! -L ${files[0]} ]] || fail "expected one $suffix"
if [[ $1 == android ]]; then
    info=$(aapt dump badging "${files[0]}")
    grep -Fq "package: name='dev.waltr.app' versionCode='$code' versionName='$BUILD_VERSION'" <<< "$info" ||
        fail 'unexpected APK identity'
else
    bash ../../packaging/verify-appimage.sh "${files[0]}" "$work"
fi
install -m "$mode" "${files[0]}" "$output"
