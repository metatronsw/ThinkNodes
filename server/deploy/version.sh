#!/usr/bin/env bash
# A verziószám léptetése: server/VERSION (fő.al), és ugyanez a Sources/ThinkCore/Version.swift állandójába
# (a lapok lábléce ebből, fordításkor kerül a binárisba). Push előtt fut.
set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: server/deploy/version.sh [--major N | --set X.Y | --show | --help]

  (nothing)    increase the minor number: 1.4 -> 1.5
  --major N    set a new major version, minor from 0: --major 2 -> 2.0
  --set X.Y    set the version as given (e.g. after a mistake)
  --show       print the current version, change nothing

Writes server/VERSION and server/Sources/ThinkCore/Version.swift, and prints the new version.
The server shows it after its next build (deploy/update.sh on the server).
USAGE
}

cd "$(dirname "$0")/.."
file=VERSION
swift=Sources/ThinkCore/Version.swift
current="$(tr -d '[:space:]' < "$file" 2>/dev/null || true)"
[[ "$current" =~ ^[0-9]+\.[0-9]+$ ]] || { echo "Invalid or missing $file: '$current' (expected e.g. 1.0)" >&2; exit 1; }
major="${current%%.*}" minor="${current##*.}"

case "${1:-}" in
    "") next="$major.$((minor + 1))" ;;
    --major)
        [[ "${2:-}" =~ ^[0-9]+$ ]] || { usage >&2; exit 2; }
        next="$2.0" ;;
    --set)
        [[ "${2:-}" =~ ^[0-9]+\.[0-9]+$ ]] || { usage >&2; exit 2; }
        next="$2" ;;
    --show) echo "$current"; exit 0 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

printf '%s\n' "$next" > "$file"
cat > "$swift" <<SWIFT
// A ThinkNodes verziószáma (a lapok láblécében). Ne kézzel írd: a \`server/deploy/version.sh\` állítja a \`server/VERSION\`
// fájlból, push előtt. Fordításkor kerül a binárisba.
package let thinkNodesVersion = "$next"
SWIFT
echo "$next"
