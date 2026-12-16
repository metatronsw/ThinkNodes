#!/usr/bin/env bash
# Témakörönkénti tesztfuttatás: csak azokat a Swift- és JS-teszteket futtatja, amelyeket a módosítás érint.
# A szkript bash 4+ elemeket használ (asszociatív tömb); a macOS /bin/bash 3.2-je helyett egy újabbal indul újra.
if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
    for candidate in /opt/local/bin/bash /opt/homebrew/bin/bash /usr/local/bin/bash; do
        if [ -x "$candidate" ] && [ "$("$candidate" -c 'echo ${BASH_VERSINFO[0]}')" -ge 4 ]; then exec "$candidate" "$0" "$@"; fi
    done
    echo "A test.sh bash 4 vagy újabb verziót igényel (pl. MacPorts: port install bash; Homebrew: brew install bash)." >&2
    exit 2
fi
set -uo pipefail

usage() {
    cat <<'EOF'
Használat: server/test.sh [KAPCSOLÓK] [TÉMA...]

Téma nélkül a git szerinti módosításokból (commitolatlan + új fájlok) választ témát.

Kapcsolók:
  --all        Minden teszt (Swift és JS), a teljes méretű teljesítménytesztekkel.
  --swift      Csak a Swift-tesztek (a választott témákból).
  --js         Csak a JS-tesztek (a választott témákból).
  --since REF  A módosítások a REF óta (pl. HEAD~3, main); alapból a commitolatlan változások.
  --list       Csak kiírja, mit futtatna, és miért.
  --help       Ez a súgó.

Témák:
  table      Táblázatmotor (ThinkTable, Public/table, közös tesztesetek)
  highlight  Kódszínezés (ThinkHighlight)
  markdown   Vászon-markdown és szövegdobozok
  editor     Szerkesztő (Public/*.js) – gestures.mjs
  render     SVG-renderelés, témák, bélyegképek
  routing    Circuit vonalak váza és közös törzse (LineBundles.swift, OrthoLine.swift)
  worksheet  Munkalapformátum, útvonalak, teljes HTTP-körút
  collab     Közös szerkesztés, munkamenetek
  access     Jogosultságok, jelszavak
  files      Csatolmányok, közös fájlok
  web        .web prezentációk
  package    Projektcsomag (ZIP export/import)
  chart      Grafikon (Public/chart.js)
  structure  Struktúra-konténer (Public/structure-boxes.js, Public/schema-boxes.js)
  link       Linkelőnézet
  track      Log / hibakövető (ThinkTrack modul és szerveroldali illesztése)
  mcp        MCP-végpont külső AI-nak (vázlat, tokenek, eszközök)
  core       Minden Swift-teszt (Model.swift, Server.swift, Package.swift … módosításakor)

Környezet:
  THINKNODES_JOBS   Fordítási szálak száma (alapból macOS-en 3, Linuxon 8, a magok számánál több soha)
  THINKNODES_SWIFT  Swift 6 (alapból ~/X-Code/RunTime/Swift/6.0.3, swiftly vagy a PATH)
  THINKNODES_NODE   Node.js (alapból a PATH, majd ~/X-Code/RunTime/NodeJS)

A Swift-tesztek mindig debug buildet használnak (release build: deploy/build.sh).
EOF
}

cd "$(dirname "$0")"
server_dir="$PWD"

# --- Témák: tesztfájlok és a hozzájuk tartozó forrásútvonalak -------------------------------
# swift_files: Tests/ThinkNodesTests vagy Tests/ThinkTableTests alatti fájlok; js_files: Tests/Editor alatti fájlok.
declare -A swift_files js_files
swift_files[table]="ThinkTableTests/*.swift"
js_files[table]="table-engine.mjs table-fuzz.mjs"
swift_files[markdown]="ThinkNodesTests/CanvasMarkdownTests.swift ThinkNodesTests/TextNoteTests.swift"
js_files[markdown]="text-flow.mjs text-indent.mjs"
js_files[editor]="commands.mjs gestures.mjs menu-shape.mjs mouse.mjs instances.mjs history.mjs sheet-patch.mjs sheet-print.mjs laser.mjs text-flow.mjs text-indent.mjs wires.mjs sketch.mjs source-layout.mjs web-live.mjs guide.mjs arrange-core.mjs circuit-core.mjs circuit-tail.mjs layout-labels.mjs text-lines.mjs drag-ghost.mjs"
js_files[render]="text-flow.mjs wires.mjs sketch.mjs box-names.mjs youtube.mjs source-layout.mjs"
swift_files[render]="ThinkNodesTests/RenderingTests.swift ThinkNodesTests/ThemeTests.swift ThinkNodesTests/StaticBoxesTests.swift ThinkNodesTests/ExportTests.swift ThinkNodesTests/YouTubeTests.swift ThinkNodesTests/WebFontsTests.swift ThinkNodesTests/PreviewThumbnailTests.swift"
swift_files[routing]="ThinkNodesTests/LineBundlesTests.swift"
js_files[routing]="wires.mjs"
swift_files[highlight]="ThinkHighlightTests/*.swift"
js_files[highlight]="highlight.mjs source-layout.mjs"
swift_files[worksheet]="ThinkNodesTests/WorksheetTests.swift ThinkNodesTests/HomePinTests.swift ThinkNodesTests/StaticCompressionTests.swift"
swift_files[collab]="ThinkNodesTests/CollaborationTests.swift ThinkNodesTests/WorksheetPatchTests.swift ThinkNodesTests/SheetFingerprintTests.swift ThinkNodesTests/RoomLockTests.swift"
js_files[collab]="sheet-patch.mjs sheet-print.mjs"
swift_files[access]="ThinkNodesTests/AccessTests.swift ThinkNodesTests/AuditFixTests.swift ThinkNodesTests/AccountTests.swift"
swift_files[files]="ThinkNodesTests/AttachmentTests.swift ThinkNodesTests/SharedFilesTests.swift ThinkNodesTests/FolderFilesTests.swift"
swift_files[web]="ThinkNodesTests/WebPresentationTests.swift ThinkNodesTests/ServerRasterTests.swift"
js_files[web]="web-live.mjs"
swift_files[package]="ThinkNodesTests/ProjectPackageTests.swift"
js_files[package]="package-upload.mjs"
js_files[chart]="chart.mjs"
js_files[structure]="structure-boxes.mjs schema-boxes.mjs box-names.mjs"
swift_files[link]="ThinkNodesTests/LinkPreviewTests.swift"
swift_files[track]="ThinkTrackTests/*.swift ThinkNodesTests/TrackRoutesTests.swift ThinkNodesTests/TrackSecurityTests.swift"
swift_files[mcp]="ThinkNodesTests/McpTests.swift ThinkNodesTests/McpViewTests.swift ThinkNodesTests/SheetCheckTests.swift ThinkNodesTests/SheetLayoutTests.swift"
all_topics="table highlight markdown editor render routing worksheet collab access files web package chart structure link track mcp core"

# Módosított fájl (a server/ mappához képest) → témák. Üres eredmény: nincs hozzá teszt (dokumentáció, ikonok…).
topics_for() {
    case "$1" in
        Sources/ThinkTable/*|Public/table/*|Tests/TableFixtures/*|Tests/ThinkTableTests/*|Tests/Editor/table-*) echo table ;;
        Sources/*/TableFiles.swift) echo "table files" ;;
        Sources/*/CanvasMarkdown.swift|Tests/Fixtures/canvas-markdown.json) echo "markdown editor render" ;;
        Tests/ThinkNodesTests/CanvasMarkdownTests.swift|Tests/ThinkNodesTests/TextNoteTests.swift) echo markdown ;;
        Public/package.js|Tests/Editor/package-upload.mjs) echo "package editor" ;;
        Public/chart.js|Public/lib/d3-chart.js|Tests/Editor/chart.mjs) echo "chart editor" ;;
        Public/structure-boxes.js|Public/schema-boxes.js|Public/structure-types.json|Tests/Editor/structure-boxes.mjs|Tests/Editor/schema-boxes.mjs) echo "structure editor" ;;
        Tests/Editor/box-names.mjs|Tests/Fixtures/box-names.json) echo "render structure" ;;
        Public/geometry.js|Public/sketch.js|Tests/Fixtures/text-flow.json|Tests/Editor/text-flow.mjs|Tests/Fixtures/source-layout.json|Tests/Editor/source-layout.mjs|Tests/Fixtures/wires.json|Tests/Editor/wires.mjs|Tests/Fixtures/sketch.json|Tests/Editor/sketch.mjs) echo "editor render" ;;
        Public/youtube.js|Tests/Editor/youtube.mjs|Tests/Fixtures/youtube.json) echo "render editor" ;;
        Public/log.js|Public/log-badge.js) echo track ;;
        Public/web-live.js|Public/web-bridge.js|Public/web-snapshot.js|Tests/Editor/web-live.mjs) echo "web editor" ;;
        docs/hotkeys.json|docs/guide.template.html|Public/utmutato.html|tools/generate-guide.py) echo editor ;;
        # Vonalgráf: a szerver (MCP find_lines / find_path) és a szerkesztő parancsai (commands.js) ugyanazt számolják; a
        # Mcp.swift eszközlistáját a commands.mjs is ellenőrzi (minden eszköz parancs vagy indokolt kivétel).
        Sources/*/LineGraph.swift|Sources/*/Mcp.swift|Public/commands.js|Tests/Editor/commands.mjs) echo "mcp editor" ;;
        Tests/Editor/*|Public/*.js) echo editor ;;
        Sources/*/Rendering.swift|Sources/*/Theme.swift|Sources/*/Sketch.swift|Public/themes/*|docs/theme.schema.json) echo render ;;
        Tests/ThinkNodesTests/RenderingTests.swift|Tests/ThinkNodesTests/ThemeTests.swift) echo render ;;
        Sources/ThinkHighlight/*|Tests/ThinkHighlightTests/*) echo "highlight render" ;;
        Public/highlight/*|Tests/Editor/highlight.mjs|Tests/Fixtures/highlight.json|Tests/Fixtures/highlight/*) echo highlight ;;
        Sources/*/Mcp*.swift|Tests/ThinkNodesTests/McpTests.swift) echo mcp ;;
        # A Circuit vonal váza és közös törzse: a rajzoló és az MCP is használja.
        Sources/*/LineBundles.swift|Sources/*/OrthoLine.swift) echo "routing render mcp" ;;
        Tests/Fixtures/bundles.json) echo "routing editor" ;;
        Sources/*/StaticBoxes.swift|Sources/*/PreviewRaster.swift|Sources/*/WebFonts.swift) echo render ;;
        Sources/*/FolderFiles.swift) echo files ;;
        Sources/*/ServerRaster.swift|Sources/*/WebScripts.swift|Sources/*/WebUpdate.swift) echo web ;;
        Sources/*/Collaboration.swift|Sources/*/PageUpdates.swift) echo "collab access" ;;
        # Módosításalapú szinkron: a lapok különbsége két nyelven, közös esetekkel (docs/szinkron-modositasok-plan.md).
        Sources/*/WorksheetPatch.swift|Public/sheet-patch.js|Tests/Editor/sheet-patch.mjs|Tests/Fixtures/sheet-patch.json|Tests/ThinkNodesTests/WorksheetPatchTests.swift) echo collab ;;
        Sources/*/SheetFingerprint.swift|Tests/Editor/sheet-print.mjs|Tests/Fixtures/sheet-print.json|Tests/ThinkNodesTests/SheetFingerprintTests.swift) echo collab ;;
        Tests/ThinkNodesTests/CollaborationTests.swift|Tests/ThinkNodesTests/RoomLockTests.swift) echo collab ;;
        Tests/ThinkNodesTests/AccessTests.swift) echo access ;;
        Sources/*/NodeTypes.swift) echo "files worksheet" ;;
        Tests/ThinkNodesTests/AttachmentTests.swift|Tests/ThinkNodesTests/SharedFilesTests.swift) echo files ;;
        Sources/*/WebPresentation.swift) echo "web files" ;;
        Tests/ThinkNodesTests/WebPresentationTests.swift) echo web ;;
        Sources/*/ProjectPackage.swift|Tests/ThinkNodesTests/ProjectPackageTests.swift) echo package ;;
        Sources/*/LinkPreview.swift|Tests/ThinkNodesTests/LinkPreviewTests.swift) echo link ;;
        Sources/ThinkTrack/*|Tests/ThinkTrackTests/*|Sources/*/TrackRoutes.swift|Sources/*/TrackAccess.swift|Tests/ThinkNodesTests/TrackRoutesTests.swift|Tests/ThinkNodesTests/TrackSecurityTests.swift) echo track ;;
        Tests/ThinkNodesTests/WorksheetTests.swift) echo worksheet ;;
        # Minden más Swift-forrás (Model, Server, WorksheetFile …), a csomagleírás és a közös tesztsegéd: minden Swift-teszt.
        Tests/ThinkNodesTests/HTTPTestSupport.swift) echo core ;;
        # Egyetlen tesztfájl módosítása: csak az a fájl fut (a fenti, témához kötött tesztfájlok a témájukat futtatják).
        Tests/ThinkNodesTests/*Tests.swift) echo "file:$1" ;;
        Sources/*|Tests/*|Package.swift|Package.resolved|Patches/*|test.sh) echo core ;;
        *) ;;
    esac
}

# --- Kapcsolók ---------------------------------------------------------------------------------
want_swift=1 want_js=1 list_only=0 since="" selected="" perf_tests=0
while (($#)); do
    case "$1" in
        --all) selected="$all_topics"; perf_tests=1 ;;
        --swift) want_js=0 ;;
        --js) want_swift=0 ;;
        --since) since="${2:?--since: hiányzik a REF}"; shift ;;
        --list) list_only=1 ;;
        --help|-h) usage; exit 0 ;;
        -*) printf 'Ismeretlen kapcsoló: %s\n' "$1" >&2; usage >&2; exit 2 ;;
        *)
            if [[ " $all_topics " != *" $1 "* ]]; then printf 'Ismeretlen téma: %s\n' "$1" >&2; exit 2; fi
            selected+=" $1" ;;
    esac
    shift
done

if [[ -z "${selected// /}" ]]; then
    if [[ -n "$since" ]]; then
        changed="$(git diff --name-only --relative "$since" -- . 2>/dev/null)"
    else
        changed="$(git diff --name-only --relative HEAD -- . 2>/dev/null; git ls-files --others --exclude-standard -- . 2>/dev/null)"
    fi
    if [[ -z "$changed" ]]; then
        echo "Nincs módosítás a server/ alatt. Téma megadása vagy --all: mindent futtat."
        exit 0
    fi
    while IFS= read -r file; do
        [[ -z "$file" ]] && continue
        found="$(topics_for "$file")"
        if ((list_only)); then printf '  %-60s → %s\n' "$file" "${found:-(nincs teszt)}"; fi
        selected+=" $found"
    done <<<"$changed"
fi
# Teljes méretű teljesítménytesztek (nagy lap útkeresése, ellenőrzése): csak ha az útkereső vagy az MCP közvetlenül
# érintett, vagy --all; a „core” miatti teljes futásban kis lapon futnak (Tests: fullSizePerfTests).
[[ " $selected " == *" routing "* || " $selected " == *" mcp "* ]] && perf_tests=1
export THINKNODES_PERF_TESTS="$perf_tests"
[[ " $selected " == *" core "* ]] && selected+=" $all_topics"
selected="$(tr ' ' '\n' <<<"$selected" | awk 'NF && !seen[$0]++' | tr '\n' ' ')"

# --- Kiválasztott tesztek ----------------------------------------------------------------------
swift_all=0 swift_list=() js_list=()
for topic in $selected; do
    [[ "$topic" == core ]] && { swift_all=1; continue; }
    [[ "$topic" == file:* ]] && { [[ -f "${topic#file:}" ]] && swift_list+=("${topic#file:}"); continue; }
    for pattern in ${swift_files[$topic]:-}; do
        for file in Tests/$pattern; do [[ -f "$file" ]] && swift_list+=("$file"); done
    done
    for name in ${js_files[$topic]:-}; do js_list+=("Tests/Editor/$name"); done
done
((want_swift)) || { swift_all=0; swift_list=(); }
((want_js)) || js_list=()
# Több témához is tartozó teszt (pl. text-flow.mjs: editor és render) csak egyszer fut: kétszer indítva a két példány
# ugyanabba a naplófájlba írna.
if ((${#js_list[@]})); then mapfile -t js_list < <(printf '%s\n' "${js_list[@]}" | awk '!seen[$0]++'); fi
if ((${#swift_list[@]})); then mapfile -t swift_list < <(printf '%s\n' "${swift_list[@]}" | awk '!seen[$0]++'); fi

# A Swift Testing szűrője: a fájlokban lévő @Test függvények neve.
swift_filter=""
if ((!swift_all && ${#swift_list[@]})); then
    names="$(awk '/@Test/ { pending = 1 } pending && match($0, /func [A-Za-z0-9_]+/) {
                 print substr($0, RSTART + 5, RLENGTH - 5); pending = 0 }' "${swift_list[@]}" | sort -u | paste -sd'|' -)"
    [[ -n "$names" ]] && swift_filter="\\.($names)\\("
fi

printf 'Témák: %s\n' "${selected:-(nincs)}"
if ((swift_all)); then echo "Swift: minden teszt"
elif ((${#swift_list[@]})); then printf 'Swift: %s\n' "${swift_list[*]#Tests/}"
else echo "Swift: –"; fi
if ((${#js_list[@]})); then printf 'JS:    %s\n' "${js_list[*]#Tests/Editor/}"; else echo "JS:    –"; fi
((list_only)) && exit 0

failures=()
started=$SECONDS

# --- JS ----------------------------------------------------------------------------------------
if ((${#js_list[@]})); then
    node_bin="${THINKNODES_NODE:-$(command -v node || true)}"
    if [[ -z "$node_bin" && -x "$HOME/X-Code/RunTime/NodeJS/current/bin/node" ]]; then
        node_bin="$HOME/X-Code/RunTime/NodeJS/current/bin/node"
    fi
    if [[ -z "$node_bin" ]]; then
        echo "Node.js nem található (deploy/install.sh, vagy THINKNODES_NODE)." >&2
        failures+=("JS: nincs Node.js")
    else
        # A JS-tesztek a háttérben, egymással párhuzamosan futnak, miközben a Swift fordít; a kimenetük a végén,
        # tesztenként egyben jelenik meg (js_finish).
        js_logs="$(mktemp -d -t thinknodes-test-js)"
        for test in "${js_list[@]}"; do
            name="${test#Tests/Editor/}"
            ( "$node_bin" "$test" >"$js_logs/$name.log" 2>&1; echo $? >"$js_logs/$name.status" ) &
        done
    fi
fi
js_finish() {
    [[ -n "${js_logs:-}" ]] || return 0
    wait
    for test in "${js_list[@]}"; do
        name="${test#Tests/Editor/}"
        printf '\n== %s\n' "$name"
        cat "$js_logs/$name.log"
        [[ "$(cat "$js_logs/$name.status" 2>/dev/null)" == 0 ]] || failures+=("$name")
    done
    rm -rf "$js_logs"
}

# --- Swift -------------------------------------------------------------------------------------
if ((swift_all || ${#swift_list[@]})); then
    swift_bin="${THINKNODES_SWIFT:-}"
    if [[ -z "$swift_bin" ]]; then
        for candidate in "$HOME/X-Code/RunTime/Swift/6.0.3/usr/bin/swift" "$HOME/.swiftly/bin/swift" \
                         "$HOME/.local/share/swiftly/bin/swift" "$(command -v swift || true)"; do
            if [[ -n "$candidate" && -x "$candidate" ]] &&
                "$candidate" --version 2>/dev/null | grep -Eq 'Swift version ([6-9]|[1-9][0-9])\.'; then
                swift_bin="$candidate"; break
            fi
        done
    fi
    if [[ -z "$swift_bin" ]]; then
        echo "Swift 6 nem található (deploy/install.sh, vagy THINKNODES_SWIFT)." >&2
        failures+=("Swift: nincs Swift 6")
    else
        # Ugyanazok a cache-útvonalak, mint a deploy/build.sh-ban, különben minden futás újrafordítana.
        if [[ ! -d .build/checkouts ]]; then
            echo "Első build: deploy/build.sh --debug (csomagok és javítások)"
            deploy/build.sh --debug || exit 1
        fi
        export PATH="$(dirname "$swift_bin"):$PATH"
        export CLANG_MODULE_CACHE_PATH="$server_dir/.build/module-cache"
        export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
        swift_paths=(--cache-path "$server_dir/.build/package-cache" --config-path "$server_dir/.build/package-config"
                     --security-path "$server_dir/.build/package-security" --disable-automatic-resolution)
        printf '\n== Swift build (debug)\n'
        build_started=$SECONDS
        build_log="$(mktemp -t thinknodes-test-build)"
        # Fordítási szálak (mint a deploy/build.sh-ban): macOS-en legfeljebb 3, Linuxon 8, a magok számánál több soha.
        cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
        if [[ "$(uname -s)" == Darwin ]]; then jobs=3; else jobs=8; fi
        ((jobs > cores)) && jobs="$cores"
        [[ "${THINKNODES_JOBS:-}" =~ ^[1-9][0-9]*$ ]] && jobs="$THINKNODES_JOBS"
        "$swift_bin" build --build-tests -j "$jobs" "${swift_paths[@]}" >"$build_log" 2>&1
        build_status=$?
        # Csak a saját modulok fordítása és a hibák látszanak.
        grep -E 'error:|Compiling (ThinkNodes|ThinkTable)|Build complete' "$build_log"
        rm -f "$build_log"
        if ((build_status != 0)); then
            failures+=("Swift build")
        else
            printf 'Build: %d s\n' "$((SECONDS - build_started))"
            printf '\n== Swift tesztek\n'
            filter=()
            [[ -n "$swift_filter" ]] && filter=(--filter "$swift_filter")
            # A Vapor naplóját (kérésenként egy sor, a tesztek szándékos 4xx válaszai is) elrejti;
            # a hibák és az összegzés látszik.
            "$swift_bin" test --skip-build "${swift_paths[@]}" "${filter[@]}" 2>&1 |
                grep -av -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.+-]+ [a-z]+ codes\.vapor' |
                grep -aE '✘|failed|error:|Expectation|Test run|recorded an issue'
            [[ ${PIPESTATUS[0]} -ne 0 ]] && failures+=("Swift tesztek")
        fi
    fi
fi

js_finish
printf '\nIdő: %d s\n' "$((SECONDS - started))"
if ((${#failures[@]})); then
    printf 'HIBA: %s\n' "${failures[*]}"
    exit 1
fi
echo "Rendben."
