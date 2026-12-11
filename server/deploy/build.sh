#!/usr/bin/env bash
# Build the ThinkNodes server (macOS or Fedora Linux). Updating from GitHub: deploy/update.sh.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: server/deploy/build.sh [--debug] [--update-packages] [--pinned] [--help]

Builds the ThinkNodes server on macOS or Fedora Linux from the local files as they are
(updating from GitHub is deploy/update.sh). The binary stays in the build folder:
server/.build/release/thinknodes (--debug: server/.build/debug/thinknodes). run.sh starts
it from there; deploy/daemon.sh moves it to server/thinknodes for the systemd service.

Package versions:
  macOS (development machine): the pinned versions of the Package.resolved in git are kept
    (packages a newer Swift needs on top of them are resolved and written to the local file).
  Linux (server): after every successful build the package versions and the Swift are saved
    (.build/last-good.resolved, .build/last-good.swift).
    By default (everyday update, deploy/update.sh) the last good versions and the last good
    Swift are used: the packages (Vapor, swift-nio, BoringSSL …) are already compiled, so only
    what changed in ThinkNodes is compiled again. If that build fails, it is retried with the
    newest compatible versions and the newest usable Swift. After the build it checks whether
    newer package versions exist (swift package update --dry-run: only a look-up, nothing is
    changed or compiled) and lists them (also in .build/package-updates.txt, which
    deploy/update.sh repeats at its end); use them with --update-packages.
    --update-packages (deploy/daemon.sh): the newest compatible versions (swift package update)
    with the newest usable Swift (deploy/swift.env SWIFT_LINUX=latest, installed by install.sh);
    a new version means compiling its package and everything that depends on it again. If the
    build fails, it is retried with the last good versions, then with the last good Swift too.
    The last fallback in both cases is the Package.resolved of git; only if every combination
    fails does the script stop. Without saved versions (first build) it works as
    --update-packages. The local Package.resolved is not committed (deploy/update.sh discards it).

On Linux, run as root: stale SwiftPM lock files in /tmp are removed, and if the checkout
belongs to another user (on the server: thinknodes), the build runs as that user
(runuser), so no root-owned file gets into .build.

Options:
  --debug            Build the debug configuration instead of release.
  --update-packages  Linux: the newest compatible package versions and the newest usable Swift
                     (see above; deploy/daemon.sh, deploy/update.sh --update-packages).
  --pinned           Linux: use the Package.resolved of git as on macOS (no update, no fallback).
  --help             Show this help.

Environment:
  THINKNODES_BUILD_SYSTEM  Linux: SwiftPM build system (default: native; Swift Build cannot read the
                     version of the GNU linker on Fedora).
  THINKNODES_JOBS    Parallel compile jobs (default: 3 on macOS, 8 on Linux, never more than the cores).
  THINKNODES_SWIFT   Swift executable to use as it is (default: the version in deploy/swift.env – Linux:
                     the newest usable /opt/swift-<version> for latest, else /opt/swift-<SWIFT_LINUX>;
                     macOS: ~/X-Code/RunTime/Swift/<SWIFT_MACOS>, swiftly or the PATH; another version
                     is not picked up automatically).
EOF
}

script="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")/.."
original_args=("$@")

configuration=release
pinned=false
update_packages=false
while (($#)); do
    case "$1" in
        --debug) configuration=debug ;;
        --update-packages) update_packages=true ;;
        --pinned) pinned=true ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s (see --help)\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

case "$(uname -s)" in
    Darwin) platform=macOS ;;
    Linux) platform=Linux; [[ -f /etc/fedora-release ]] && platform=Fedora ;;
    *) printf 'Unsupported system: %s\n' "$(uname -s)" >&2; exit 1 ;;
esac
[[ "$platform" == macOS ]] && pinned=true

# --- Linux, run as root --------------------------------------------------------------------
# SwiftPM zárfájljai a /tmp-ben vannak (a .build útvonalából képzett előtaggal: …_.build.lock, …_.build_Package.resolved.lock
# stb.). Ha a thinknodes felhasználó hagyta ott őket, a root a Fedora fs.protected_regular védelme miatt nem nyithatja meg
# őket („invalid access to /tmp/…lock”): ezek törlődnek. Ha a checkout nem a rooté, a fordítás a tulajdonos nevében fut.
if [[ "$platform" != macOS && $EUID -eq 0 ]]; then
    for build_dir in "$PWD/.build" "$(pwd -P)/.build"; do
        rm -f "/tmp/$(printf '%s' "$build_dir" | tr '/' '_')"*.lock
    done
fi
source deploy/as-owner.sh
run_as_checkout_owner "$script" ${original_args[@]+"${original_args[@]}"}
printf 'Platform: %s\n' "$platform"

# --- Swift toolchain ---------------------------------------------------------------------
# A Swift-verzió a deploy/swift.env-ből (Linux: a swift.org toolchainje /opt/swift-<verzió>, install.sh telepíti; macOS:
# a fejlesztőgépé). A Fedora swift-lang csomagját nem veszi fel (a 6.3.2-je egy függőség fordításakor összeomlott).
# THINKNODES_SWIFT-tel más is megadható.
source deploy/swift.env
if [[ "$platform" == macOS ]]; then swift_version="$SWIFT_MACOS"; else swift_version="$SWIFT_LINUX"; fi
swift_bin="${THINKNODES_SWIFT:-}"
if [[ -z "$swift_bin" && "$platform" != macOS && "$swift_version" == latest ]]; then
    # Az install.sh által használhatónak jelölt toolchainek közül a legújabb.
    choice="$(for dir in /opt/swift-*; do
        [[ -f "$dir/.thinknodes-ok" && -x "$dir/usr/bin/swift" ]] && printf '%s\n' "$dir"
    done | sort -V | tail -1)"
    [[ -n "$choice" ]] && swift_bin="$choice/usr/bin/swift"
elif [[ -z "$swift_bin" ]]; then
    for candidate in "$HOME/X-Code/RunTime/Swift/$swift_version/usr/bin/swift" "/opt/swift-$swift_version/usr/bin/swift" \
                     "$HOME/.swiftly/bin/swift" "$HOME/.local/share/swiftly/bin/swift" "$(command -v swift || true)"; do
        if [[ -n "$candidate" && -x "$candidate" ]] && "$candidate" --version 2>/dev/null | grep -q "Swift version $swift_version "; then
            swift_bin="$candidate"; break
        fi
    done
fi
if [[ -z "$swift_bin" ]] || ! "$swift_bin" --version 2>/dev/null | grep -Eq 'Swift version ([6-9]|[1-9][0-9])\.'; then
    printf 'Swift %s not found. Run server/deploy/install.sh, or set THINKNODES_SWIFT.\n' "$swift_version" >&2
    exit 1
fi

# Linux, napi frissítés (--update-packages nélkül): ha nincs még elmentett csomagverzió (első fordítás), úgy fut, mint
# --update-packages-szel. Egyébként az a Swift, amellyel legutóbb sikerült, ha még megvan: egy közben telepített újabb
# Swift miatt a .build ne forduljon újra (azt a daemon.sh veszi fel, --update-packages-szel).
newest_swift="$swift_bin"
last_good_swift="$(cat .build/last-good.swift 2>/dev/null || true)"
if [[ "$pinned" == false && "$update_packages" == false ]]; then
    if [[ ! -f .build/last-good.resolved ]]; then
        printf 'No saved package versions yet: resolving the newest ones\n'
        update_packages=true
    elif [[ -z "${THINKNODES_SWIFT:-}" && -n "$last_good_swift" && -x "$last_good_swift" ]]; then
        swift_bin="$last_good_swift"
    fi
fi

# A .build ehhez a fordítóhoz igazítása: másik (vagy ismeretlen) fordítóval épült modulok és gyorsítótárak nem
# használhatók tovább, ezek törlődnek; a letöltött csomagforrások (checkouts, repositories, package-cache) maradnak.
use_swift() {
    swift_bin="$1"
    export PATH="$(dirname "$swift_bin"):$PATH"
    swift_line="$("$swift_bin" --version 2>&1 | grep -m1 'Swift version')"
    printf 'Swift: %s (%s)\n' "$swift_line" "$swift_bin"
    if [[ -d .build && "$(cat .build/.swift-version 2>/dev/null)" != "$swift_line" ]]; then
        printf 'New Swift version for this .build: compiling everything again\n'
        find .build -mindepth 1 -maxdepth 1 ! -name checkouts ! -name repositories ! -name package-cache \
            ! -name package-config ! -name package-security ! -name artifacts ! -name workspace-state.json \
            ! -name 'last-good.*' ! -name Package.resolved.git -exec rm -rf {} +
    fi
    mkdir -p .build
    printf '%s\n' "$swift_line" > .build/.swift-version
}
use_swift "$swift_bin"

# --- Browser libraries (served from Public/vendor) ----------------------------------------
mkdir -p Public/vendor
download() {
    local destination="Public/vendor/$1" temporary
    [[ -s "$destination" ]] && return
    printf 'Downloading %s\n' "$1"
    temporary="$(mktemp Public/vendor/.download.XXXXXX)"
    if ! curl --fail --silent --show-error --location --connect-timeout 10 --max-time 60 "$2" --output "$temporary"; then
        rm -f "$temporary"
        printf 'Download failed: %s\n' "$2" >&2
        exit 1
    fi
    chmod 0644 "$temporary"
    mv "$temporary" "$destination"
}
cdn=https://cdn.jsdelivr.net/npm
download vue.js "$cdn/vue@3.5.24/dist/vue.runtime.global.prod.js"
# d3: only the zoom and selection modules are used; the bundle is in the repository (Public/lib/d3-zoom.js, deploy/d3-slim.sh).

# --- Build -------------------------------------------------------------------------------
# Compiler and package-manager caches stay inside the checkout.
mkdir -p .build/module-cache .build/package-cache .build/package-config .build/package-security
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift_paths=(
    --cache-path "$PWD/.build/package-cache"
    --config-path "$PWD/.build/package-config"
    --security-path "$PWD/.build/package-security"
)

# Swift 6.0.3 with a macOS SDK older than 15 needs two concurrency annotations (Patches/).
if [[ "$platform" == macOS && "$(xcrun --sdk macosx --show-sdk-version | cut -d. -f1)" -lt 15 ]]; then
    "$swift_bin" package "${swift_paths[@]}" --disable-automatic-resolution resolve
    for patch in Patches/*.patch; do
        name="${patch##*/}"
        checkout=".build/checkouts/${name%.patch}"
        if ! git -C "$checkout" apply --reverse --check "$PWD/$patch" 2>/dev/null; then
            git -C "$checkout" apply "$PWD/$patch"
        fi
    done
fi

# Fordítási szálak: a fejlesztőgépen (macOS, 8 GB memória) legfeljebb 3, a szerveren (Linux) legfeljebb 8 – több
# párhuzamos fordító a memóriát fogyasztja el. A gép magjainál több soha; THINKNODES_JOBS-szal más is kérhető.
cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
if [[ "$platform" == macOS ]]; then jobs=3; else jobs=8; fi
((jobs > cores)) && jobs="$cores"
[[ "${THINKNODES_JOBS:-}" =~ ^[1-9][0-9]*$ ]] && jobs="$THINKNODES_JOBS"
# Linux: a SwiftPM saját (native) fordítórendszere. Az újabb Swift (6.4) alapból a Swift Buildet használja, ami a linkert
# Apple-módra kérdezi (`ld -version_details`), és a Fedora GNU ld-jének válaszán elakad („Could not parse output … as
# JSON”). THINKNODES_BUILD_SYSTEM-mel más is kérhető (pl. swiftbuild).
build_system=()
if [[ "$platform" != macOS ]]; then build_system=(--build-system "${THINKNODES_BUILD_SYSTEM:-native}"); fi
# compile VERSIONS: VERSIONS = update (newest compatible), pinned (the Package.resolved as it is) or a saved
# Package.resolved to start from. Then the build itself may not resolve anything further
# (--disable-automatic-resolution). Returns 1 on failure (set -e does not apply inside a condition).
compile() {
    built_with="$1"   # a legutóbbi (sikeres fordításnál: a használt) csomagverzió-forrás
    case "$1" in
        update)
            printf '== Packages: newest compatible versions ==\n'
            "$swift_bin" package "${swift_paths[@]}" update || return 1 ;;
        pinned)
            # The pinned versions are kept; a Swift version whose manifests need more packages than the pins list
            # (e.g. Swift 6.2+: async-http-client needs swift-configuration) gets them resolved here.
            "$swift_bin" package "${swift_paths[@]}" resolve || return 1 ;;
        *)
            printf '== Packages: %s ==\n' "$1"
            cp "$1" Package.resolved || return 1
            "$swift_bin" package "${swift_paths[@]}" resolve || return 1 ;;
    esac
    # A native rendszer elavultságáról szóló figyelmeztetés kiszűrve: tudatosan használjuk (lásd fent), csak zaj.
    "$swift_bin" build "${swift_paths[@]}" ${build_system[@]+"${build_system[@]}"} --disable-automatic-resolution -c "$configuration" -j "$jobs" --product thinknodes \
        2> >(grep --line-buffered -v -- "'--build-system native' has been deprecated" >&2) || return 1
}

if [[ "$pinned" == true ]]; then
    compile pinned
else
    # Linux: the Package.resolved of git (made on the development machine) is kept aside as the last fallback.
    # (--update-packages: newest, then last good versions, then last good Swift too; otherwise: last good, then newest.)
    [[ -f Package.resolved ]] && cp Package.resolved .build/Package.resolved.git
    if [[ "$update_packages" == false ]]; then
        # Napi frissítés: a legutóbb sikeres verziók; a csomagok le vannak fordítva, csak a ThinkNodes változása fordul.
        if compile .build/last-good.resolved; then
            :
        elif printf '\nBuild with the last good package versions failed: retrying with the newest ones\n' >&2 &&
             use_swift "$newest_swift" && compile update; then
            printf 'warning: built with the newest package versions; the last good ones fail (see above)\n' >&2
        elif [[ -f .build/Package.resolved.git ]] && printf '\nRetrying with the Package.resolved of git\n' >&2 &&
             compile .build/Package.resolved.git; then
            printf 'warning: built with the package versions of git; the others fail (see above)\n' >&2
        else
            printf '\nThe build failed with every combination tried (see above).\n' >&2
            exit 1
        fi
    elif compile update; then
        :
    elif [[ -f .build/last-good.resolved ]] && printf '\nBuild with the newest packages failed: retrying with the last good versions\n' >&2 &&
         compile .build/last-good.resolved; then
        printf 'warning: built with the last good package versions; the newest ones fail (see above)\n' >&2
    elif [[ -f .build/last-good.resolved && -n "$last_good_swift" && "$last_good_swift" != "$newest_swift" && -x "$last_good_swift" ]] &&
         printf '\nRetrying with the last good Swift too (%s)\n' "$last_good_swift" >&2 &&
         use_swift "$last_good_swift" && compile .build/last-good.resolved; then
        printf 'warning: built with the last good Swift and package versions; Swift %s fails (see above)\n' "$newest_swift" >&2
    elif [[ -f .build/Package.resolved.git ]] && printf '\nRetrying with the Package.resolved of git\n' >&2 &&
         use_swift "$newest_swift" && compile .build/Package.resolved.git; then
        printf 'warning: built with the package versions of git; the newest ones fail (see above)\n' >&2
    else
        printf '\nThe build failed with every combination tried (see above).\n' >&2
        exit 1
    fi
fi
built=".build/$configuration/thinknodes"
[[ -x "$built" ]] || { printf 'Build finished, but %s is missing.\n' "$built" >&2; exit 1; }
if [[ "$platform" != macOS ]] && command -v ldd >/dev/null && ldd "$built" | grep -q 'not found'; then
    printf 'Missing shared libraries:\n' >&2
    ldd "$built" | grep 'not found' >&2
    exit 1
fi
if [[ "$pinned" == false ]]; then
    cp Package.resolved .build/last-good.resolved
    printf '%s\n' "$swift_bin" > .build/last-good.swift
fi
printf '\nBuilt: %s/%s\n' "$PWD" "$built"

# --- Available package updates (Linux, built without the newest versions) ------------------------------------------
# Csak jelzés: a `swift package update --dry-run` a hálózaton megnézi a legújabb kompatibilis verziókat, de semmit nem
# változtat (a Package.resolved, a checkoutok és a lefordított modulok maradnak), és nem fordít. A lista a
# .build/package-updates.txt-be is kerül, ezt az update.sh a végén megismétli. Hálózati hiba a fordítást nem érinti.
updates_file=.build/package-updates.txt
rm -f "$updates_file"
if [[ "$platform" != macOS && "$pinned" == false && "$built_with" != update ]]; then
    printf '\n== Package updates (check only, nothing is changed) ==\n'
    limit=()
    command -v timeout >/dev/null && limit=(timeout 300)
    if dry_run="$(${limit[@]+"${limit[@]}"} "$swift_bin" package "${swift_paths[@]}" update --dry-run 2>/dev/null)"; then
        changes="$(printf '%s\n' "$dry_run" | grep -E '^[~+-] ' || true)"
        if [[ -n "$changes" ]]; then
            printf '%s\n' "$changes" > "$updates_file"
            printf 'Newer package versions are available (this build does not use them):\n'
            sed 's/^/  /' "$updates_file"
            printf 'To build with them: deploy/update.sh --update-packages (or deploy/daemon.sh); every package\nwith a new version and everything that depends on it is compiled again.\n'
        else
            printf 'The packages are up to date.\n'
        fi
    else
        printf 'warning: could not check for package updates (network?); the build is not affected\n' >&2
    fi
fi
