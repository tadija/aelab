#!/bin/sh
# Build the native executable and package a previously built production dashboard.
set -eu
platform=${1:?usage: package-release.sh macos-arm64|macos-x86_64|linux-arm64|linux-x86_64}
case "$platform:$(uname -s):$(uname -m)" in
  macos-arm64:Darwin:arm64|macos-x86_64:Darwin:x86_64|linux-arm64:Linux:aarch64|linux-x86_64:Linux:x86_64) ;;
  *) echo "Platform does not match native host: $platform" >&2; exit 1 ;;
esac
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"
version=$(cat VERSION)
# Stable numeric tags match the tap's release updater contract.
if ! printf '%s\n' "$version" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; then
  echo 'Binary releases require a stable numeric VERSION (for example 0.2.1)' >&2; exit 1
fi
if [ "${GITHUB_REF_TYPE:-}" = tag ]; then
  [ "$GITHUB_REF_NAME" = "$version" ] || { echo 'Tag must equal VERSION' >&2; exit 1; }
fi
[ -s Frontend/dist/index.html ] || { echo 'Build the production dashboard first: npm ci --prefix Frontend && npm run build --prefix Frontend' >&2; exit 1; }
python3 Scripts/generate-api.py --check
build=$(sh Scripts/build-metadata.sh --build)
if [ "$build" = unknown ]; then
  echo 'Binary releases require a Git commit hash or BUILD file' >&2; exit 1
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
set -- -c release --product aelab
case "$platform" in linux-*) set -- "$@" --static-swift-stdlib ;; esac
swift --version
swift build "$@"
bin=$(swift build "$@" --show-bin-path)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT HUP INT TERM
mkdir -p "$stage/package/bin" "$stage/package/config" "$stage/unpacked" dist
cp "$bin/aelab" "$stage/package/bin/"
case "$platform" in macos-*) python3 Scripts/package-macos.py "$stage/package/bin/aelab" ;; esac
cp -R Frontend/dist "$stage/package/public"
cp Docs/Config/aelab.example.json "$stage/package/config/"
cp README.md LICENSE VERSION "$stage/package/"
printf '%s\n' "$build" > "$stage/package/BUILD"
archive="aelab-$version-$platform.tar.gz"
tar -czf "dist/$archive" -C "$stage/package" .
tar -xzf "dist/$archive" -C "$stage/unpacked"
# Exercise the extracted distribution from an unrelated cwd with an isolated home.
python3 Scripts/tests/package-smoke.py "$stage/unpacked"
executable="$stage/unpacked/bin/aelab"
case "$platform" in
  macos-*)
    python3 Scripts/package-macos.py --check "$executable" > "dist/$archive.dependencies.txt"
    ;;
  linux-*)
    ldd "$executable" > "dist/$archive.dependencies.txt"
    if grep -E 'not found|libswift|libFoundation|libdispatch|/swift/' "dist/$archive.dependencies.txt"; then exit 1; fi
    ;;
esac
cd dist
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$archive" > "$archive.sha256"
  sha256sum -c "$archive.sha256"
else
  shasum -a 256 "$archive" > "$archive.sha256"
  shasum -a 256 -c "$archive.sha256"
fi
