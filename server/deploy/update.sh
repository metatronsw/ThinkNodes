#!/usr/bin/env bash
# Update ThinkNodes: git pull, release build and – if the systemd service runs from this checkout – replace and restart it.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: server/deploy/update.sh [--no-pull] [--no-build] [--update-packages] [--start] [--help]

Updates this checkout and the running server:
  1. git pull of the current branch from GitHub (fast-forward only). If that fails, or tracked
     files have local changes, it offers to reset the checkout to an exact copy of the GitHub
     branch: local changes and untracked files are discarded, ignored data (projects/, .build/)
     is kept. server/Package.resolved is generated: a local change to it is discarded.
     If update.sh itself changed with the pull, it continues with the new version.
     Then the runtime tools that an update may have added (now: jpegtran and libvips for the canvas images):
     on Fedora as root a missing one is installed with dnf; elsewhere it is only reported. The
     server runs without them, so a failure here does not stop the update.
  2. release build (deploy/build.sh). On Linux with the package versions and the Swift of the
     last successful build, so the packages (Vapor, swift-nio …) are not compiled again, only
     what changed in ThinkNodes; --update-packages: the newest compatible versions and the newest
     usable Swift (as deploy/daemon.sh does). Without --update-packages it then lists the newer
     package versions that exist (a look-up only; repeated at the end). If it fails, it stops
     here: the running service and its binary are left as they are.
  3. if the systemd service 'thinknodes' runs from this checkout (Fedora, set up by daemon.sh):
     a trial start of the new binary first (deploy/trial.sh: an empty temporary data folder, test
     mode, another local port); if it does not start or answer, nothing is replaced. Then, if it
     is running: stop, the new binary to server/thinknodes and a copy of the web files (Public/)
     to server/thinknodes.public, start. The running server serves its own copy, so the new web
     files of the pull do not reach it before the restart. On stop the server tells the open
     editors that it restarts: they save at once (it waits up to 5 s), and after the restart every
     open page reloads itself (an editor only once everything is saved). If it is installed but
     not running, only the files are replaced (--start: start it too). Without a service (macOS,
     a development machine) the build stays in .build/release.

On Linux, run as root: the git pull and the build run as the owner of the checkout (on the
server: thinknodes; runuser), so no root-owned file gets into .git or .build; the service is
replaced as root.

Options:
  --no-pull   Skip the git pull (build and replace what is in the checkout).
  --no-build  Only the git pull (no build, no restart; used by run.sh --update).
  --update-packages  Build with the newest compatible package versions and the newest usable
              Swift (deploy/build.sh --update-packages; used by daemon.sh). Takes longer: every
              package with a new version is compiled again with everything that depends on it.
  --start     Start the service even if it was not running (used by daemon.sh).
  --help      Show this help.
EOF
}

script="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")/.."
pull=true build=true start=false pull_step=false
build_args=()
original_args=("$@")
while (($#)); do
    case "$1" in
        --no-pull) pull=false ;;
        --no-build) build=false ;;
        --update-packages) build_args+=(--update-packages) ;;
        --start) start=true ;;
        --pull-step) pull_step=true ;;   # belső: csak a git pull, a checkout tulajdonosaként (lent)
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s (see --help)\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

source deploy/as-owner.sh

# A teljes futás ideje (indítástól a befejezésig) a végén, hiba esetén is. Az indulás idejét a környezet viszi át, ha a
# frissítés után a szkript új változata folytatja (exec); a --pull-step belső lépés, az nem ír ki időt.
export THINKNODES_UPDATE_STARTED="${THINKNODES_UPDATE_STARTED:-$(date +%s)}"
report_elapsed() {
    local status=$? elapsed=$(( $(date +%s) - THINKNODES_UPDATE_STARTED ))
    printf '\nTotal time: %d min %d s%s\n' $((elapsed / 60)) $((elapsed % 60)) "$([[ $status -eq 0 ]] || printf ' (failed, exit %d)' "$status")"
}
[[ "$pull_step" == true ]] || trap report_elapsed EXIT

# --- 1. git pull (a checkout tulajdonosaként) ------------------------------------------------------------------------

reset_to_remote() {
    local branch="$1"
    printf '\nThe checkout differs from origin/%s:\n' "$branch"
    git status --short | sed 's/^/  /'
    git log --oneline FETCH_HEAD..HEAD 2>/dev/null | sed 's/^/  local commit: /'
    if [[ ! -t 0 ]]; then
        printf 'Not interactive: run it in a terminal to reset.\n' >&2
        exit 1
    fi
    read -r -p "Discard all of the above and make an exact copy of origin/$branch? [y/N] " answer
    if [[ "$answer" != [yY]* ]]; then
        printf 'Stopped. The checkout is unchanged.\n' >&2
        exit 1
    fi
    git reset --hard FETCH_HEAD
    git clean -fd -- "$(git rev-parse --show-toplevel)"
}

git_pull() {
    git rev-parse --git-dir >/dev/null 2>&1 || { printf 'Not a git checkout: %s\n' "$PWD" >&2; exit 1; }
    local branch
    branch="$(git symbolic-ref --quiet --short HEAD)" || { printf 'No active git branch.\n' >&2; exit 1; }
    # Package.resolved is regenerated by the package resolution of build.sh (other Swift versions add pins): not a real change.
    git diff --quiet -- Package.resolved || git checkout -- Package.resolved
    printf 'Updating from origin/%s...\n' "$branch"
    GIT_TERMINAL_PROMPT=0 git fetch --no-tags origin "refs/heads/$branch"
    # Csak a követett fájlok helyi változása akadály; a nem követett csak akkor, ha a frissítés felülírná – akkor a
    # fast-forward úgyis elbukik, és jön a visszaállítás.
    if [[ -n "$(git status --porcelain --untracked-files=no)" ]] || ! git merge --ff-only --quiet FETCH_HEAD; then
        reset_to_remote "$branch"
    fi
    printf 'Checkout: %s\n' "$(git log --oneline -1)"
}

if [[ "$pull_step" == true ]]; then
    git_pull
    exit 0
fi

if [[ "$pull" == true ]]; then
    printf '== Update from GitHub ==\n'
    before="$(cksum < "$script")"
    # Rootként a tulajdonos nevében (runuser), hogy a .git ne kerüljön root tulajdonba; egyébként helyben.
    as_checkout_owner "$script" --pull-step
    if [[ "$(cksum < "$script")" != "$before" ]]; then
        printf 'update.sh changed with the update: continuing with the new version\n'
        rest=()
        for arg in ${original_args[@]+"${original_args[@]}"}; do [[ "$arg" == --no-pull ]] || rest+=("$arg"); done
        exec "$script" --no-pull ${rest[@]+"${rest[@]}"}
    fi
fi
[[ "$build" == true ]] || exit 0

# --- 1b. runtime tools --------------------------------------------------------------------------------------------

# Külső futásidejű eszközök, amelyeket egy frissítés hozott magával (az install.sh csomaglistájával együtt bővül,
# "program:Fedora-csomag" alakban). A már telepített Fedora szerveren a szokásos frissítés pótolja a hiányzót (rootként);
# másutt csak szól. A hiányuk nem hiba: a szerver nélkülük is fut, csak az adott gyorsítás marad ki.
#   jpegtran      – a vászon képei: progresszív JPEG → alap JPEG (Sources/ThinkCore/DisplayImage.swift)
#   vipsthumbnail – a vászon képeinek méretszintjei, libvips (DisplayImage.swift, docs/kepvaltozatok-plan.md)
runtime_tools=("jpegtran:libjpeg-turbo-utils" "vipsthumbnail:vips-tools")
for entry in "${runtime_tools[@]}"; do
    tool="${entry%%:*}"
    package="${entry#*:}"
    command -v "$tool" >/dev/null && continue
    if [[ -f /etc/fedora-release && $EUID -eq 0 ]] && command -v dnf >/dev/null; then
        printf '== Runtime tool: %s (dnf install %s) ==\n' "$tool" "$package"
        dnf install -y "$package" || printf 'warning: %s could not be installed; the server runs without it (see deploy/install.sh)\n' "$package" >&2
    else
        printf 'note: %s is missing; the server runs without it. To install: server/deploy/install.sh (Fedora package: %s)\n' "$tool" "$package"
    fi
done

# --- 2. release build ---------------------------------------------------------------------------------------------

printf '== Build ==\n'
# A build.sh rootként maga adja át a futást a checkout tulajdonosának. Ha nem sikerül, itt megáll (set -e): a futó
# szolgáltatás és a bináris érintetlen marad.
deploy/build.sh ${build_args[@]+"${build_args[@]}"}
built="$PWD/.build/release/thinknodes"
binary="$PWD/thinknodes"
[[ -x "$built" ]] || { printf 'Build finished, but %s is missing.\n' "$built" >&2; exit 1; }

# --- 3. a futó szolgáltatás cseréje -------------------------------------------------------------------------------

# Csak a systemd-szolgáltatás (Fedora, daemon.sh), és csak ha ebből a checkoutból fut.
service_dir=""
if [[ "$(uname -s)" == Linux ]] && command -v systemctl >/dev/null && systemctl cat thinknodes >/dev/null 2>&1; then
    service_dir="$(systemctl show -p WorkingDirectory --value thinknodes 2>/dev/null || true)"
fi
if [[ -z "$service_dir" || "$service_dir" != "$PWD" ]]; then
    printf 'Built: %s\n' "$built"
    [[ -n "$service_dir" ]] && printf 'The thinknodes service runs from %s, not from this checkout: it was not touched.\n' "$service_dir"
    exit 0
fi
if [[ $EUID -ne 0 ]]; then
    printf 'Built: %s\nReplacing the running service needs root: sudo %s --no-pull\n' "$built" "$script" >&2
    exit 1
fi

printf '== Trial start ==\n'
# Az új bináris előbb próbaindul (ideiglenes, üres adatmappán, másik porton, a checkout tulajdonosaként); ha nem indul
# el vagy nem válaszol, nincs csere: a futó szolgáltatás és a bináris érintetlen marad.
if ! as_checkout_owner "$PWD/deploy/trial.sh" "$built"; then
    printf 'The new build failed its trial start: the running service and its binary are left as they are.\n' >&2
    exit 1
fi

printf '== Service ==\n'
# A böngészős fájlok másolata a bináris mellé (a szerver ezt szolgálja ki, ServerFolder.publicDirectory): előre elkészül,
# a csere a leállítás után egy átnevezés.
public_copy="$PWD/thinknodes.public"
rm -rf "$public_copy.new"
cp -a Public "$public_copy.new"
was_running=false
systemctl is-active --quiet thinknodes && was_running=true
if [[ "$was_running" == true ]]; then
    printf 'Stopping thinknodes...\n'
    systemctl stop thinknodes
fi
if ! mv -f "$built" "$binary"; then
    rm -rf "$public_copy.new"
    [[ "$was_running" == true ]] && systemctl start thinknodes
    printf 'Could not replace %s: the old binary is kept%s.\n' "$binary" "$([[ "$was_running" == true ]] && printf ' and was started again')" >&2
    exit 1
fi
rm -rf "$public_copy"
mv "$public_copy.new" "$public_copy"
if [[ "$was_running" == true || "$start" == true ]]; then
    printf 'Starting thinknodes...\n'
    systemctl start thinknodes
    systemctl --no-pager --lines=5 status thinknodes || true
else
    printf 'New binary and web files in place: %s (the service was not running; start it: systemctl start thinknodes)\n' "$binary"
fi
# A build.sh által talált újabb csomagverziók (csak jelzés; a build kiírta, de a próbaindítás és a csere kimenete
# elfedi): itt a végén még egyszer.
if [[ -s .build/package-updates.txt ]]; then
    printf '\nNewer package versions are available (not used yet):\n'
    sed 's/^/  /' .build/package-updates.txt
    printf 'To build with them: sudo %s --update-packages (or deploy/daemon.sh)\n' "$script"
fi
