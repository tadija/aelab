#!/bin/sh
# Shared checkout/build identity; needs no Swift, Node or Python runtime.
set -eu
export LC_ALL=C
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
version=$(cat "$root/VERSION")
case "$version" in *[!0-9A-Za-z.+-]*|'') printf '%s\n' 'VERSION must contain a Semantic Version, such as 0.1.0' >&2; exit 1 ;; esac
if ! awk -v value="$version" 'BEGIN {
  number="(0|[1-9][0-9]*)"
  identifier="(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
  pattern="^" number "\\." number "\\." number "(-" identifier "(\\." identifier ")*)?(\\+[0-9A-Za-z-]+(\\.[0-9A-Za-z-]+)*)?$"
  exit !(value ~ pattern)
}'; then
  printf '%s\n' 'VERSION must contain a Semantic Version, such as 0.1.0' >&2
  exit 1
fi
build=unknown
in_repo=false
repository=$(git -C "$root" rev-parse --show-toplevel 2>/dev/null || true)
if [ -n "$repository" ] && [ "$(CDPATH= cd -- "$repository" && pwd -P)" = "$root" ]; then
  in_repo=true
  build=$(git -C "$root" rev-parse --verify 'HEAD^{commit}' 2>/dev/null || printf '%s' unknown)
fi
if [ "$build" = unknown ] && [ -f "$root/BUILD" ]; then build=$(cat "$root/BUILD"); fi
if [ "$build" != unknown ]; then
  case "$build" in *[!0-9a-fA-F]*|'') printf '%s\n' 'BUILD must contain a full Git commit hash' >&2; exit 1 ;; esac
  case "${#build}" in 40|64) ;; *) printf '%s\n' 'BUILD must contain a full Git commit hash' >&2; exit 1 ;; esac
  build=$(printf '%s' "$build" | tr 'A-F' 'a-f')
fi
short=$(printf '%.7s' "$build")
display="$version ($short)"
case "${1:-}" in
  --version) printf '%s\n' "$display" ;;
  --build) printf '%s\n' "$build" ;;
  --generate)
    [ "$#" -eq 2 ] || { printf '%s\n' 'Expected generated-source output directory' >&2; exit 1; }
    dirty_build=
    dirty_display=
    if [ "$in_repo" = true ] && [ "$build" != unknown ]; then
      dirty=$(git -C "$root" status --porcelain=v1 --untracked-files=all 2>/dev/null || true)
      if [ -n "$dirty" ]; then
        dirty_hash=$(
          {
            printf '%s\n' "$dirty"
            git -C "$root" diff HEAD --no-ext-diff --binary 2>/dev/null || true
            git -C "$root" -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null | while IFS= read -r rel; do
              printf 'U:%s\n' "$rel"
              if [ -L "$root/$rel" ]; then
                readlink -- "$root/$rel" 2>/dev/null || true
              elif [ -f "$root/$rel" ]; then
                git -C "$root" hash-object -- "$root/$rel" 2>/dev/null || true
              fi
            done
          } | git hash-object --stdin
        )
        dirty_short=$(printf '%.7s' "$dirty_hash")
        dirty_build="$build-dirty.$dirty_short"
        dirty_display="$version ($short-dirty.$dirty_short)"
      fi
    fi
    mkdir -p "$2"
    temporary=$(mktemp "$2/.metadata.XXXXXX")
    trap 'rm -f "$temporary"' EXIT HUP INT TERM
    if [ -n "$dirty_build" ]; then
      printf '%s\n' '// Generated from VERSION and source build metadata. Do not edit.' \
        'public enum AelabVersion {' \
        "    public static let current = \"$version\"" \
        '    #if DEBUG' \
        "    public static let build = \"$dirty_build\"" \
        "    public static let display = \"$dirty_display\"" \
        '    #else' \
        "    public static let build = \"$build\"" \
        "    public static let display = \"$display\"" \
        '    #endif' \
        '}' > "$temporary"
    else
      printf '%s\n' '// Generated from VERSION and source build metadata. Do not edit.' \
        'public enum AelabVersion {' \
        "    public static let current = \"$version\"" \
        "    public static let build = \"$build\"" \
        "    public static let display = \"$display\"" \
        '}' > "$temporary"
    fi
    output="$2/AelabVersion.swift"
    if ! cmp -s "$temporary" "$output"; then mv "$temporary" "$output"; fi
    ;;
  *) printf '%s\n' 'Use --version, --build or --generate OUTPUT_DIRECTORY' >&2; exit 1 ;;
esac
