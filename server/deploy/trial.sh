#!/usr/bin/env bash
# Az új bináris próbaindítása a csere előtt (update.sh, így a daemon.sh is): ideiglenes, üres adatmappán, tesztmódban,
# a helyi gépen (127.0.0.1) egy szabad porton (THINKNODES_TRIAL_PORT, alapból 18888-tól). Az éles adatmappát nem
# érinti, és a futó szolgáltatás közben fut tovább. Ha 60 mp-en belül válaszol a főoldal (2xx / 3xx), sikeres (0);
# különben a napló vége kiíródik, és 1 – ilyenkor az update.sh nem cserél.
#
# Használat: server/deploy/trial.sh BINARY
set -euo pipefail
binary="${1:?usage: deploy/trial.sh BINARY}"
[[ "$binary" == /* ]] || binary="$PWD/$binary"
cd "$(dirname "$0")/.."
command -v curl >/dev/null || { printf 'curl not found: the trial start needs it.\n' >&2; exit 1; }

port="${THINKNODES_TRIAL_PORT:-18888}"
for _ in $(seq 1 20); do
    curl -s -o /dev/null --max-time 1 "http://127.0.0.1:$port/" || break
    port=$((port + 1))
done
data="$(mktemp -d "${TMPDIR:-/tmp}/thinknodes-trial.XXXXXX")"
log="$data.log"
"$binary" --test --http --port:"$port" --project:"$data/Projects" >"$log" 2>&1 &
pid=$!
cleanup() {
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    rm -rf "$data" "$log"
}
trap cleanup EXIT

printf 'Trial start of %s on port %s...\n' "$binary" "$port"
for _ in $(seq 1 120); do
    if ! kill -0 "$pid" 2>/dev/null; then
        printf 'The new binary exited during the trial start:\n' >&2
        tail -n 30 "$log" >&2
        exit 1
    fi
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "http://127.0.0.1:$port/" || true)"
    if [[ "$code" =~ ^[23] ]]; then
        printf 'Trial start OK (HTTP %s).\n' "$code"
        exit 0
    fi
    sleep 0.5
done
printf 'The new binary did not answer within 60 s:\n' >&2
tail -n 30 "$log" >&2
exit 1
