#!/usr/bin/env bash
# Set up ThinkNodes as a systemd service on a Fedora server.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: sudo server/deploy/daemon.sh [--dir:PATH] [--no-pull] [--help]

Sets up and updates ThinkNodes as a systemd service on Fedora Linux:
  - creates the 'thinknodes' system user
  - creates the data folders /var/lib/thinknodes/Projects and /var/lib/thinknodes/tls
  - creates the settings file /var/lib/thinknodes/thinknodes.env if it is missing (an existing one is kept);
    the Google sign-in is switched on there, see server/deploy/GOOGLE.md
  - clones the repository to the install folder (default: the checkout the script runs from, if it is
    already an installed one – owned by the 'thinknodes' user –, otherwise /opt/ThinkNodes) if it is not there yet,
    otherwise updates it from GitHub (deploy/update.sh --no-build)
  - updates the environment (deploy/install.sh): the system packages ThinkNodes needs to their
    newest version, and the newest Swift from swift.org (deploy/swift.env SWIFT_LINUX=latest);
    if the new Swift cannot be used, the previous one stays
  - installs and enables thinknodes.service (HTTPS on port 443)
  - builds and replaces the binary with deploy/update.sh --no-pull --update-packages --start: a new release build
    as the thinknodes user with the newest compatible Swift packages (if they fail: the last good
    versions); if the build succeeds: stop, the new binary to server/thinknodes, start; if it
    fails, the running service and its binary are left as they are
and finally prints how to add an admin account, update and follow the logs.
Run server/deploy/install.sh first. For everyday updates deploy/update.sh is enough (git pull,
build with the package versions of the last good build, restart); run daemon.sh again to also
update the system packages, Swift, the Swift packages and the service file.

Options:
  --dir:PATH  Install folder of the checkout (default: this checkout if it is an installed one, else /opt/ThinkNodes).
  --no-pull   Skip the GitHub update and build the checkout as it is.
  --help      Show this help.
EOF
}

install_dir=""
pull=true
original_args=("$@")
while (($#)); do
    case "$1" in
        --dir:*) install_dir="${1#--dir:}" ;;
        --no-pull) pull=false ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s (see --help)\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

if [[ "$(uname -s)" != Linux || ! -f /etc/fedora-release ]]; then
    printf 'This script is for Fedora Linux.\n' >&2
    exit 1
fi
if [[ $EUID -ne 0 ]]; then
    printf 'Run it as root: sudo %s\n' "$0" >&2
    exit 1
fi

source_dir="$(cd "$(dirname "$0")/../.." && pwd)"
# Telepítési mappa: a megadott (`--dir:`), különben az a checkout, amelyből a szkript fut, ha az már telepített (a
# thinknodes felhasználóé, pl. /opt/thinknodes) – így a frissítés `--dir` nélkül is a futó telepítést frissíti –,
# egyébként /opt/ThinkNodes.
if [[ -z "$install_dir" ]]; then
    if [[ -d "$source_dir/.git" && "$(stat -c %U "$source_dir" 2>/dev/null)" == thinknodes ]]; then
        install_dir="$source_dir"
    else
        install_dir=/opt/ThinkNodes
    fi
fi
data_dir=/var/lib/thinknodes
unit=/etc/systemd/system/thinknodes.service
env_file="$data_dir/thinknodes.env"

printf '== User and folders ==\n'
id thinknodes >/dev/null 2>&1 ||
    useradd --system --home-dir "$data_dir" --create-home --shell /sbin/nologin thinknodes
install -d -o thinknodes -g thinknodes -m 0750 "$data_dir" "$data_dir/Projects"
install -d -o thinknodes -g thinknodes -m 0700 "$data_dir/tls"
# Settings of the service (secrets): readable by the thinknodes user only. An existing file is never overwritten.
if [[ ! -e "$env_file" ]]; then
    install -o thinknodes -g thinknodes -m 0600 /dev/null "$env_file"
    cat > "$env_file" <<'EOF'
# ThinkNodes service settings, read by systemd at start (NAME=value lines, no quotes, no spaces around =).
# After a change: sudo systemctl restart thinknodes
#
# Google sign-in (server/deploy/GOOGLE.md). Both values are needed; remove the leading # to switch it on.
#THINKNODES_GOOGLE_CLIENT_ID=
#THINKNODES_GOOGLE_CLIENT_SECRET=
# Only if users reach the server at another address than the server sees (e.g. behind a proxy):
#THINKNODES_GOOGLE_REDIRECT=https://example.com/login/google/callback
EOF
fi
chown thinknodes:thinknodes "$env_file"
chmod 0600 "$env_file"

printf '== Checkout: %s ==\n' "$install_dir"
if [[ ! -d "$install_dir/.git" ]]; then
    # A forrás-checkout más felhasználóé is lehet (pl. a thinknodes felhasználóé): rootként a git ezt „dubious
    # ownership”-nek veszi, ezért erre az egy lekérdezésre megbízhatónak jelöljük.
    origin="$(git -c safe.directory="$source_dir" -C "$source_dir" remote get-url origin 2>/dev/null || true)"
    if [[ -z "$origin" ]]; then
        printf 'Cannot read the GitHub address (origin) of %s.
If ThinkNodes is already installed elsewhere, give its folder: %s --dir:/opt/thinknodes
' "$source_dir" "$0" >&2
        exit 1
    fi
    git clone "$origin" "$install_dir"
fi
chown -R thinknodes:thinknodes "$install_dir"
# Az update.sh root-ként hívva a git pullt és a fordítást a checkout tulajdonosaként végzi (deploy/as-owner.sh).
if [[ "$pull" == true ]]; then
    self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
    before="$(cksum < "$self")"
    "$install_dir/server/deploy/update.sh" --no-build
    if [[ "$self" == "$install_dir/server/deploy/daemon.sh" && "$(cksum < "$self")" != "$before" ]]; then
        printf 'daemon.sh changed with the update: continuing with the new version\n'
        exec "$self" --no-pull ${original_args[@]+"${original_args[@]}"}
    fi
fi

printf '== Environment (install.sh) ==\n'
# Rendszercsomagok és a legújabb Swift. Ha nem sikerül (pl. nincs hálózat), a build a meglévő Swifttel próbálkozik.
"$install_dir/server/deploy/install.sh" ||
    printf 'warning: install.sh failed (see above): building with the Swift already installed\n' >&2
chown -R thinknodes:thinknodes "$install_dir"

binary="$install_dir/server/thinknodes"
# A .web képek szerveres raszterezése (Sources/ThinkCore/ServerRaster.swift): a fej nélküli Chrome helye (install.sh
# telepíti: chromium-headless). Csak akkor fut, ha az Admin bekapcsolja és projektenként engedélyezi; hiányában a képek a
# böngészőben készülnek. A Chrome a szolgáltatás felhasználójaként fut (saját homokozóval); ha az nem indul, az Admin
# panel kiírja az okát (szükség esetén: THINKNODES_CHROMIUM_NO_SANDBOX=1 a $env_file fájlban).
chromium_line="# No headless Chrome found: server-side .web rasterizing is unavailable (install.sh installs chromium-headless)."
for candidate in /usr/lib64/chromium-browser/headless_shell /usr/bin/chromium-headless-shell /usr/bin/chromium-browser /usr/bin/chromium; do
    if [[ -x "$candidate" ]]; then chromium_line="Environment=THINKNODES_CHROMIUM=$candidate"; break; fi
done
printf '== Service file ==\n'
cat > "$unit" <<EOF
[Unit]
Description=ThinkNodes collaboration server
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=thinknodes
Group=thinknodes
WorkingDirectory=$install_dir/server
Environment=HOME=$data_dir
# Headless Chrome for server-side .web rasterizing (switched on in the Admin panel, per project).
$chromium_line
# Settings and secrets, e.g. the Google sign-in (deploy/GOOGLE.md). Kept when daemon.sh runs again.
EnvironmentFile=-$env_file
ExecStart=$install_dir/server/run.sh --binary:$binary --project:$data_dir/Projects --tls-dir:$data_dir/tls
Restart=on-failure
RestartSec=5s
TimeoutStopSec=30s

# Runs without root, but may bind the HTTPS port 443.
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$data_dir
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
# Drop-in of the previous installer (Swift path for builds at startup) is no longer used.
rm -f /etc/systemd/system/thinknodes.service.d/install.conf
rmdir /etc/systemd/system/thinknodes.service.d 2>/dev/null || true
systemctl daemon-reload
systemctl enable thinknodes
# Fordítás és csere (update.sh): ha a fordítás sikerült, leállítás, az új bináris a server/thinknodes helyére,
# indítás; ha nem, a futó szolgáltatás érintetlen marad (set -e: itt megáll).
"$install_dir/server/deploy/update.sh" --no-pull --update-packages --start

google_state="off (to switch it on: $install_dir/server/deploy/GOOGLE.md)"
if grep -Eq '^THINKNODES_GOOGLE_CLIENT_ID=.+' "$env_file" && grep -Eq '^THINKNODES_GOOGLE_CLIENT_SECRET=.+' "$env_file"; then
    google_state="on (the log shows 'Google sign-in: enabled' at start)"
fi

cat <<EOF

ThinkNodes runs as a systemd service (HTTPS, port 443).
  Data:          $data_dir/Projects
  Settings:      $env_file
  Google sign-in: $google_state
  Certificates:  $data_dir/tls (trust ca.crt on client devices, or use your own: --tls-cert:/--tls-key: in $unit)

Admin account:   sudo runuser -u thinknodes -- $install_dir/server/run.sh --binary:$binary user admin admin --project:$data_dir/Projects
Update:          sudo $install_dir/server/deploy/update.sh   (git pull, build; if it succeeds: stop, new binary, start)
Full update:     sudo $install_dir/server/deploy/daemon.sh   (also the newest system and Swift packages, Swift and the service file)
Logs:            sudo journalctl -u thinknodes -f
Stop / start:    sudo systemctl stop thinknodes / sudo systemctl start thinknodes
EOF
