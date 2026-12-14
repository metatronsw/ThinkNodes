#!/usr/bin/env bash
# Check and install everything needed to develop, build and run ThinkNodes.
set -Eeuo pipefail
# Váratlan kilépésnél a hely kiírása (különben a set -e szó nélkül állna meg).
trap 'printf "install.sh: stopped at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

usage() {
    cat <<'EOF'
Usage: server/deploy/install.sh [--force] [--help]

Checks the development and runtime environment of ThinkNodes and installs what is missing:
  - system tools and libraries (git, curl, unzip, compilers and libraries Swift needs on Linux);
    on Fedora the listed packages are also upgraded to the newest version
  - Swift, version from server/deploy/swift.env. Linux: the official swift.org toolchain in
    /opt/swift-<version>; with SWIFT_LINUX=latest the newest release on swift.org. It is signature
    checked, the shared libraries it lacks are installed with dnf (e.g. libxml2_2.13 on Fedora 45),
    and it is tested against the system C++ headers; a toolchain that passes is marked usable
    (/opt/swift-<version>/.thinknodes-ok), one that fails is removed and the previous one stays.
    Only the newest two usable toolchains (and the last one a build succeeded with) are kept.
    macOS: Xcode Command Line Tools + swiftly, the fixed SWIFT_MACOS. Fedora's own swift-lang may
    stay installed, it is not used.
  - optional: headless Chrome and fonts for server-side .web rasterizing (Fedora: chromium-headless,
    Noto / Liberation / DejaVu); a failure only warns, the images are then made in the browser
  - Node.js 22+ (editor tests) and Python 3 (tools/)
  - the Swift packages of the server (Vapor and its dependencies), resolved into server/.build
Anything else already present is left alone. Running it again is safe (deploy/daemon.sh does it on
every update).

Options:
  --force     Reinstall everything, even what is already present.
  --help      Show this help.

Environment:
  THINKNODES_SWIFT   Use this Swift executable instead of searching for one (any version: your choice).
EOF
}

force=false
while (($#)); do
    case "$1" in
        --force) force=true ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s (see --help)\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

cd "$(dirname "$0")/.."
# A Swift-verziók egy helyen: deploy/swift.env (SWIFT_LINUX, SWIFT_LINUX_PLATFORM, SWIFT_MACOS, SWIFT_RELEASE_KEY).
source deploy/swift.env
if [[ "$(uname -s)" == Linux ]]; then swift_version="$SWIFT_LINUX"; else swift_version="$SWIFT_MACOS"; fi
swift_platform="$SWIFT_LINUX_PLATFORM"
ok() { printf '  ok       %s\n' "$*"; }
doing() { printf '  install  %s\n' "$*"; }
warn() { printf '  warning  %s\n' "$*" >&2; }

sudo_cmd=()
[[ $EUID -ne 0 ]] && sudo_cmd=(sudo)

# SWIFT_LINUX=latest: a swift.org kiadáslistájából a legújabb kiadás és hozzá a gép Fedorájához legközelebbi, nem újabb
# Fedora-építés (ha nincs ilyen, a legújabb). Kiírja: "<verzió> <platform>"; hálózati hibánál üres.
latest_linux_swift() {
    local fedora list
    fedora="$(rpm -E %fedora 2>/dev/null || echo 0)"
    list="$(curl --fail --location --silent --show-error --connect-timeout 10 --max-time 60 \
        https://www.swift.org/api/v1/install/releases.json)" || return 0
    printf '%s' "$list" | python3 -I -c '
import json, re, sys
fedora, arch = int(sys.argv[1]), sys.argv[2]
best = None
for release in json.load(sys.stdin):
    name = release.get("name", "")
    if not re.fullmatch(r"\d+\.\d+(\.\d+)?", name):
        continue
    builds = []
    for platform in release.get("platforms", []):
        match = re.fullmatch(r"Fedora (\d+)", platform.get("name", ""))
        if match and arch in platform.get("archs", []):
            builds.append(int(match.group(1)))
    if not builds:
        continue
    fitting = [number for number in builds if number <= fedora]
    build = max(fitting) if fitting else max(builds)
    key = tuple(int(part) for part in name.split("."))
    if best is None or key > best[0]:
        best = (key, name, "fedora%d" % build)
if best:
    print(best[1], best[2])
' "$fedora" "$(uname -m)"
}

# A használhatónak jelölt toolchainek (/opt/swift-<verzió>/.thinknodes-ok), verzió szerint növekvő sorrendben.
usable_linux_toolchains() {
    local dir
    for dir in /opt/swift-*; do
        [[ -f "$dir/.thinknodes-ok" && -x "$dir/usr/bin/swift" ]] && printf '%s\n' "$dir"
    done | sort -V
}

if [[ "$(uname -s)" == Linux && "$swift_version" == latest ]]; then
    read -r latest_version latest_platform < <(latest_linux_swift) || true
    if [[ -n "${latest_version:-}" ]]; then
        swift_version="$latest_version"
        swift_platform="$latest_platform"
    else
        fallback="$(usable_linux_toolchains | tail -1)"
        [[ -n "$fallback" ]] || { printf 'The swift.org release list could not be read, and no Swift is installed yet.\n' >&2; exit 1; }
        warn "the swift.org release list could not be read: staying with ${fallback#/opt/swift-}"
        swift_version="${fallback#/opt/swift-}"
    fi
fi

# A deploy/swift.env szerinti Swift (Linuxon a swift.org toolchainje a /opt/swift-<verzió> mappában); THINKNODES_SWIFT-tel
# bármelyik megadható.
linux_swift_dir=/opt/swift-$swift_version
find_swift() {
    local candidate
    if [[ -n "${THINKNODES_SWIFT:-}" ]]; then
        [[ -x "$THINKNODES_SWIFT" ]] && printf '%s\n' "$THINKNODES_SWIFT"
        return
    fi
    for candidate in "$HOME/X-Code/RunTime/Swift/$swift_version/usr/bin/swift" "$linux_swift_dir/usr/bin/swift" \
                     "$HOME/.swiftly/bin/swift" "$HOME/.local/share/swiftly/bin/swift" "$(command -v swift || true)"; do
        if [[ -n "$candidate" && -x "$candidate" ]] &&
            "$candidate" --version 2>/dev/null | grep -q "Swift version $swift_version "; then
            printf '%s\n' "$candidate"
            return
        fi
    done
}

install_linux_toolchain() {
    # A swift.org hivatalos csomagja (deploy/swift.env: verzió és platform), aláírás-ellenőrzéssel, rendszerszinten (/opt),
    # hogy a thinknodes szolgáltatás-felhasználó is használhassa.
    # Hibánál 1-gyel tér vissza (a hívó dönti el, hogy a korábbi toolchain marad-e).
    local work arch platform name url
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' RETURN
    arch="$(uname -m)"
    platform="$swift_platform"
    [[ "$arch" == aarch64 ]] && platform="$swift_platform-aarch64"
    name="swift-$swift_version-RELEASE-$platform"
    url="https://download.swift.org/swift-$swift_version-release/$platform/swift-$swift_version-RELEASE/$name.tar.gz"
    printf '  download https://download.swift.org/…/%s.tar.gz\n' "$name"
    curl --fail --location --silent --show-error -o "$work/$name.tar.gz" "$url" || return 1
    curl --fail --location --silent --show-error -o "$work/$name.tar.gz.sig" "$url.sig" || return 1
    # A Swift release kulcsai (deploy/swift.env, https://swift.org/keys/active/): csak ezekkel az ujjlenyomatokkal aláírt
    # csomag fogadható el. A kulcs a swift.org fájljából, ha onnan nem jön meg, kulcsszerverről; a hitelességet az
    # ujjlenyomat adja.
    local release_key keys_url major="${swift_version%%.*}"
    mkdir -m 0700 "$work/gnupg"
    for keys_url in "https://www.swift.org/keys/release-key-swift-$major.x.asc" "https://swift.org/keys/release-key-swift-$major.x.asc" \
                    https://swift.org/keys/all-keys.asc; do
        curl --fail --location --silent -o "$work/keys.asc" "$keys_url" || continue
        GNUPGHOME="$work/gnupg" gpg --batch --import "$work/keys.asc" >>"$work/import.log" 2>&1 || true
    done
    for release_key in $SWIFT_RELEASE_KEY; do
        if ! GNUPGHOME="$work/gnupg" gpg --batch --list-keys "$release_key" >/dev/null 2>&1; then
            GNUPGHOME="$work/gnupg" gpg --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys "$release_key" >>"$work/import.log" 2>&1 || true
        fi
    done
    GNUPGHOME="$work/gnupg" gpg --batch --status-fd 1 --verify "$work/$name.tar.gz.sig" "$work/$name.tar.gz" >"$work/verify.log" 2>&1 || true
    local signed_by=""
    for release_key in $SWIFT_RELEASE_KEY; do
        grep -q "^\[GNUPG:\] VALIDSIG .*$release_key" "$work/verify.log" && { signed_by="$release_key"; break; }
    done
    if [[ -z "$signed_by" ]]; then
        cat "$work/import.log" "$work/verify.log" >&2
        printf 'The signature of %s could not be verified with the release keys in deploy/swift.env (%s).\n' "$name.tar.gz" "$url" >&2
        printf 'A new major version may need its key added to SWIFT_RELEASE_KEY (https://swift.org/keys/active/).\n' >&2
        return 1
    fi
    printf '  ok       signature (Swift release key %s)\n' "$signed_by"
    "${sudo_cmd[@]}" rm -rf "$linux_swift_dir"
    "${sudo_cmd[@]}" mkdir -p "$linux_swift_dir"
    "${sudo_cmd[@]}" tar -xzf "$work/$name.tar.gz" -C "$linux_swift_dir" --strip-components=1 || return 1
}

# A toolchain programjainak és könyvtárainak hiányzó megosztott könyvtárai (ldd: „not found”), és ezek telepítése dnf-fel
# (dnf repoquery --whatprovides). A swift.org egy régebbi Fedorára épít; az újabb Fedora régi ABI-s csomagban adja a
# régi könyvtárat (Fedora 45: libxml2.so.2 → libxml2_2.13). Ha valamelyikhez nincs csomag, 1-gyel tér vissza.
install_toolchain_libraries() {
    local dir="$1" library packages missing=() unresolved=()
    mapfile -t missing < <(find "$dir/usr/bin" "$dir/usr/lib/swift/linux" -maxdepth 1 -type f \( -perm -u+x -o -name '*.so*' \) \
        -exec ldd {} + 2>/dev/null | awk '/=> not found/ { print $1 }' | sort -u)
    ((${#missing[@]})) || { ok "shared libraries of the toolchain"; return 0; }
    packages=()
    for library in "${missing[@]}"; do
        local provider
        provider="$(dnf repoquery --quiet --whatprovides "$library()(64bit)" --queryformat '%{name}\n' 2>/dev/null | sort -u | head -1)"
        if [[ -n "$provider" ]]; then packages+=("$provider"); else unresolved+=("$library"); fi
    done
    if ((${#packages[@]})); then
        doing "${packages[*]} (for ${missing[*]})"
        "${sudo_cmd[@]}" dnf install -y "${packages[@]}" || return 1
    fi
    if ((${#unresolved[@]})); then
        printf 'No Fedora package provides %s (needed by Swift %s).\n' "${unresolved[*]}" "$swift_version" >&2
        return 1
    fi
}

# Csak a legújabb két használható toolchain és az marad meg, amelyikkel a build.sh utoljára sikeresen fordított
# (.build/last-good.swift); a többi, ez a szkript által telepített (.thinknodes-ok jelű) toolchain törlődik.
prune_linux_toolchains() {
    local keep_last_good="" dir
    [[ -f .build/last-good.swift ]] && keep_last_good="$(dirname "$(dirname "$(dirname "$(cat .build/last-good.swift)")")")"
    usable_linux_toolchains | head -n -2 | while read -r dir; do
        [[ "$dir" == "$keep_last_good" || "$dir" != /opt/swift-* ]] && continue
        doing "removing old toolchain $dir"
        "${sudo_cmd[@]}" rm -rf "$dir"
    done
}

node_ok() {
    [[ -f "$HOME/X-Code/RunTime/NodeJS/env.sh" ]] && source "$HOME/X-Code/RunTime/NodeJS/env.sh"
    command -v node >/dev/null && [[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ]]
}

# A toolchain beépített clangja lefordítja-e a rendszer C++ fejléceit (a swift-crypto BoringSSL-je C++): a túl régi clang
# az újabb GCC fejléceinél elakad (Fedora 45 / GCC 16 és Swift 6.0.3). Linuxon fut.
check_cxx_headers() {
    local clang
    clang="$(dirname "$1")/clang++"
    [[ -x "$clang" ]] || return 0
    printf '#include <memory>\n#include <string>\n#include <system_error>\nint main() { return 0; }\n' |
        "$clang" -fsyntax-only -x c++ - 2>"${TMPDIR:-/tmp}/thinknodes-cxx-check.log"
}

install_swiftly_toolchain() {
    # macOS: swiftly és Swift $swift_version a felhasználó saját könyvtárában (Linuxon: install_linux_toolchain).
    local work
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' RETURN
    curl --fail --location --silent --show-error -o "$work/swiftly.pkg" https://download.swift.org/swiftly/darwin/swiftly.pkg
    installer -pkg "$work/swiftly.pkg" -target CurrentUserHomeDirectory
    "$HOME/.swiftly/bin/swiftly" init --quiet-shell-followup --assume-yes --skip-install
    "$HOME/.swiftly/bin/swiftly" install "$swift_version" --use --assume-yes
}

printf '== System (%s) ==\n' "$(uname -s)"
if [[ "$(uname -s)" == Darwin ]]; then
    if xcode-select -p >/dev/null 2>&1 && [[ "$force" == false ]]; then
        ok "Xcode Command Line Tools ($(xcode-select -p))"
    else
        doing "Xcode Command Line Tools: a system dialog opens; run this script again when it has finished."
        xcode-select --install || true
        exit 1
    fi
    for tool in git curl unzip python3; do
        command -v "$tool" >/dev/null && ok "$tool" || { printf '  missing  %s (comes with the Command Line Tools)\n' "$tool"; exit 1; }
    done
elif [[ -f /etc/fedora-release ]]; then
    packages=(git curl unzip tar gzip gnupg2 python3 nodejs
              binutils gcc gcc-c++ glibc-devel glibc-static libstdc++-devel libstdc++-static
              libcurl-devel libxml2-devel libuuid-devel libedit-devel sqlite-devel zlib-devel libicu tzdata
              librsvg2-tools libwebp-tools   # előnézeti képek: rsvg-convert, cwebp (PreviewRaster.swift; a .web képek kicsinyítése is)
              libjpeg-turbo-utils            # a vászon képei: jpegtran (DisplayImage.swift; progresszív JPEG → alap JPEG)
              vips-tools)                    # a vászon képeinek méretszintjei: vipsthumbnail, vipsheader (DisplayImage.swift)
    missing=()
    for package in "${packages[@]}"; do
        # --whatprovides: a csomagot más is adhatja (pl. zlib-devel → zlib-ng-compat-devel).
        rpm -q --whatprovides "$package" >/dev/null 2>&1 && [[ "$force" == false ]] || missing+=("$package")
    done
    if ((${#missing[@]} == 0)); then
        ok "system packages (${#packages[@]})"
    elif [[ "$force" == true ]]; then
        doing "reinstalling ${#packages[@]} system packages"
        "${sudo_cmd[@]}" dnf install -y "${packages[@]}"
        "${sudo_cmd[@]}" dnf reinstall -y "${packages[@]}"
    else
        doing "${missing[*]}"
        "${sudo_cmd[@]}" dnf install -y "${missing[@]}"
    fi
    # A szerver mindig naprakész: a felsorolt csomagok (és amit húznak) a legújabb verzióra frissülnek. A rendszer
    # többi csomagja nem; azt a gép gazdája frissíti (dnf upgrade, dnf-automatic).
    if "${sudo_cmd[@]}" dnf upgrade -y --quiet "${packages[@]}" >/dev/null; then
        ok "system packages upgraded to the newest version"
    else
        warn "dnf upgrade failed (see: sudo dnf upgrade ${packages[*]})"
    fi
else
    printf 'Unsupported system: only macOS and Fedora Linux are handled.\n' >&2
    exit 1
fi

printf '== Swift ==\n'
if [[ "$(uname -s)" == Linux && -z "${THINKNODES_SWIFT:-}" ]]; then
    # Linux: a toolchain csak akkor használható, ha minden könyvtára megvan és a clangja lefordítja a rendszer C++
    # fejléceit; ekkor kap .thinknodes-ok jelet (a build.sh SWIFT_LINUX=latest mellett a legújabb ilyet választja).
    # Ha az újonnan letöltött toolchain nem megy, törlődik, és a korábbi használható marad.
    linux_toolchain_ok() {
        install_toolchain_libraries "$linux_swift_dir" || return 1
        local swift="$linux_swift_dir/usr/bin/swift"
        "$swift" --version 2>&1 | grep -q "Swift version $swift_version " || { "$swift" --version >&2 || true; return 1; }
        if ! check_cxx_headers "$swift"; then
            head -5 "${TMPDIR:-/tmp}/thinknodes-cxx-check.log" >&2
            printf 'The clang of Swift %s cannot compile the C++ headers of this system (gcc %s).\n' \
                "$swift_version" "$(gcc -dumpversion 2>/dev/null || echo '?')" >&2
            return 1
        fi
        ok "C++ headers of the system compile with this Swift's clang"
    }
    if [[ -f "$linux_swift_dir/.thinknodes-ok" && "$force" == false ]]; then
        install_toolchain_libraries "$linux_swift_dir" || warn "libraries of Swift $swift_version are missing"
        ok "$("$linux_swift_dir/usr/bin/swift" --version 2>&1 | grep -m1 'Swift version') ($linux_swift_dir)"
    else
        if [[ -x "$linux_swift_dir/usr/bin/swift" && "$force" == false ]]; then
            ok "Swift $swift_version is in $linux_swift_dir: checking it"
            installed=true fresh=false
        else
            doing "Swift $swift_version (swift.org, $swift_platform, $linux_swift_dir)"
            fresh=true
            install_linux_toolchain && installed=true || installed=false
        fi
        if [[ "$installed" == true ]] && linux_toolchain_ok; then
            "${sudo_cmd[@]}" touch "$linux_swift_dir/.thinknodes-ok"
            ok "$("$linux_swift_dir/usr/bin/swift" --version 2>&1 | grep -m1 'Swift version') ($linux_swift_dir)"
        else
            # Csak az most letöltött toolchain törlődik; a korábban ott lévő (jel nélküli) marad.
            if [[ "$fresh" == true && -d "$linux_swift_dir" ]]; then "${sudo_cmd[@]}" rm -rf "$linux_swift_dir"; fi
            fallback="$(usable_linux_toolchains | tail -1)"
            if [[ -z "$fallback" ]]; then
                printf '\nSwift %s cannot be used on this system, and there is no earlier usable Swift.\n' "$swift_version" >&2
                printf 'Set another SWIFT_LINUX (and SWIFT_LINUX_PLATFORM) in server/deploy/swift.env: https://www.swift.org/install/linux/\n' >&2
                exit 1
            fi
            warn "Swift $swift_version cannot be used yet: staying with ${fallback#/opt/swift-} (see the messages above)"
            linux_swift_dir="$fallback"
            swift_version="${fallback#/opt/swift-}"
        fi
    fi
    swift_bin="$linux_swift_dir/usr/bin/swift"
    prune_linux_toolchains
else
    swift_bin="$(find_swift)"
    if [[ -n "$swift_bin" && "$force" == false ]]; then
        ok "$("$swift_bin" --version 2>&1 | grep -m1 'Swift version') ($swift_bin)"
    else
        [[ -n "${THINKNODES_SWIFT:-}" ]] && { printf 'THINKNODES_SWIFT=%s is not executable.\n' "$THINKNODES_SWIFT" >&2; exit 1; }
        doing "Swift $swift_version (swiftly)"
        install_swiftly_toolchain
        swift_bin="$(find_swift)"
        [[ -n "$swift_bin" ]] || { printf 'Swift %s is still not available.\n' "$swift_version" >&2; exit 1; }
        ok "$("$swift_bin" --version 2>&1 | grep -m1 'Swift version') ($swift_bin)"
    fi
fi

printf '== Preview images (rsvg-convert, cwebp) ==\n'
# A főoldali projektkártyák elmosott .webp háttérképe (Sources/ThinkCore/PreviewRaster.swift). Nélkülük a szerver
# az SVG-előnézetet adja (lassabb főoldal), ezért csak figyelmeztetünk.
if command -v rsvg-convert >/dev/null && command -v cwebp >/dev/null; then
    ok "rsvg-convert, cwebp"
elif [[ "$(uname -s)" == Darwin ]] && command -v brew >/dev/null; then
    doing "librsvg, webp (Homebrew)"
    brew install librsvg webp
else
    printf '  missing  rsvg-convert / cwebp (Fedora: librsvg2-tools libwebp-tools; MacPorts: librsvg webp)\n'
fi

printf '== Canvas images (jpegtran, libvips) ==\n'
# A szerkesztő vásznának képei (Sources/ThinkCore/DisplayImage.swift, docs/kepvaltozatok-plan.md): minden képhez kisebb
# méretszintek (libvips: vipsthumbnail, vipsheader), a progresszív JPEG-hez veszteségmentes alap JPEG változat (jpegtran)
# – Safari a vászon képeit minden újrafestésnél újra kibontja. Nélkülük a szerver az eredeti képet adja (macOS-en a
# beépített sips is készít szinteket), ezért csak figyelmeztetünk.
if command -v jpegtran >/dev/null; then
    ok "jpegtran"
elif [[ "$(uname -s)" == Darwin ]] && command -v brew >/dev/null; then
    doing "jpeg-turbo (Homebrew)"
    brew install jpeg-turbo
else
    printf '  missing  jpegtran (Fedora: libjpeg-turbo-utils; MacPorts: libjpeg-turbo; Homebrew: jpeg-turbo)\n'
fi
if command -v vipsthumbnail >/dev/null && command -v vipsheader >/dev/null; then
    ok "libvips"
elif [[ "$(uname -s)" == Darwin ]] && command -v brew >/dev/null; then
    doing "vips (Homebrew)"
    brew install vips
elif [[ "$(uname -s)" == Darwin ]]; then
    printf '  note     libvips is missing; the built-in sips makes the image levels (MacPorts: vips; Homebrew: vips)\n'
else
    printf '  missing  libvips (Fedora: vips-tools; MacPorts / Homebrew: vips)\n'
fi

printf '== Server rasterizer (headless Chrome, optional) ==\n'
# A .web képek szerveres raszterezése (Sources/ThinkCore/ServerRaster.swift, docs/szerver-raszter-plan.md): csak akkor
# fut, ha az Admin bekapcsolja és projektenként engedélyezi. Nélküle a képek a böngészőben készülnek, ezért hiba esetén
# csak figyelmeztetünk. A betűk a rendszerbetűs oldalakhoz kellenek (a .web saját webbetűi nélkülük is pontosak).
if [[ -f /etc/fedora-release ]]; then
    raster=(chromium-headless google-noto-sans-fonts google-noto-serif-fonts google-noto-color-emoji-fonts
            liberation-sans-fonts liberation-serif-fonts liberation-mono-fonts dejavu-sans-fonts)
    raster_missing=()
    for package in "${raster[@]}"; do
        rpm -q --whatprovides "$package" >/dev/null 2>&1 && [[ "$force" == false ]] || raster_missing+=("$package")
    done
    if ((${#raster_missing[@]} == 0)); then
        ok "chromium-headless and fonts"
    else
        doing "${raster_missing[*]}"
        "${sudo_cmd[@]}" dnf install -y "${raster_missing[@]}" || warn "headless Chrome or fonts could not be installed: .web images are made in the browser"
    fi
elif [[ -x "$HOME/X-Code/RunTime/Chromium/chrome-headless-shell-mac-arm64/chrome-headless-shell" || -x "$HOME/X-Code/RunTime/Chromium/chrome-headless-shell-mac-x64/chrome-headless-shell" || -x "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ]]; then
    ok "headless Chrome (local)"
else
    printf '  missing  headless Chrome (optional; macOS: Chrome for Testing chrome-headless-shell under ~/X-Code/RunTime/Chromium, or THINKNODES_CHROMIUM)\n'
fi

printf '== Node.js and Python ==\n'
if node_ok; then
    ok "node $(node --version)"
elif [[ "$(uname -s)" == Darwin ]] && command -v brew >/dev/null; then
    doing "node (Homebrew)"
    brew install node
else
    printf '  missing  Node.js 22+ (editor tests). Install it from https://nodejs.org and run this again.\n'
fi
command -v python3 >/dev/null && ok "$(python3 --version)"

printf '== Swift packages (Vapor) ==\n'
if [[ "$force" == true ]]; then
    rm -rf .build
fi
if [[ -d .build/checkouts/vapor ]]; then
    ok "already resolved in server/.build"
else
    # The pins of Package.resolved are kept; a newer Swift (e.g. 6.2+) may add packages its manifests need.
    doing "resolving Package.resolved"
    mkdir -p .build/module-cache .build/package-cache .build/package-config .build/package-security
    CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache" "$swift_bin" package \
        --cache-path "$PWD/.build/package-cache" --config-path "$PWD/.build/package-config" \
        --security-path "$PWD/.build/package-security" resolve
fi
# Root-ként futtatva a SwiftPM zárfájljai (/tmp/<a .build útvonala, / helyett _>*.lock) a root tulajdonában maradnának,
# és a thinknodes felhasználóként futó build nem férne hozzájuk.
if [[ $EUID -eq 0 && "$(uname -s)" == Linux ]]; then
    rm -f "/tmp/$(printf '%s' "$PWD/.build" | tr '/' '_')"*.lock
fi

printf '\nReady. Next: server/deploy/build.sh, then server/run.sh (see --help of each).\n'
