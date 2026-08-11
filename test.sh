#!/bin/sh

# A project's own test suite is not a user. It runs the binary many times in a
# fresh environment, which to usage telemetry is indistinguishable from many new
# machines — poche's suite alone put 363 fabricated events into the collector.
# cli-telemetry-spec §2.2.1: harnesses that run binaries must set this.
export DO_NOT_TRACK=1

# run all glane tests: each tests/*_test.src composes with the src modules.
set -e
cd "$(dirname "$0")"
./build.sh
export GLANE_BIN="$(pwd)/glane"
LIBS="src/common.src src/scan.src src/chunk.src src/extract.src src/code_xtract.src src/parse_plugin.src src/store.src src/bm25.src src/graph.src src/embed.src src/vector.src src/history.src src/context.src src/eval.src src/guide.src src/bench.src"
# note: serve.src + machweb are binary-only (HTTP); unit tests stay offline
fail=0
for t in tests/*_test.src; do
    echo "== $t" >&2
    if ! machin test $LIBS "$t"; then fail=1; fi
done

# Agent-first update contract smoke: manifest is content-hash based and --check
# returns 0 when the served artifact is the current binary.
if [ "$fail" -eq 0 ]; then
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" GLANE_UPDATE_URL="https://example.invalid/glane" ./glane version | grep -q '"version":"0.9.0"' || fail=1
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" GLANE_UPDATE_URL="https://example.invalid/glane" ./glane help-json | grep -q '"name":"update"' || fail=1
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" ./glane guide | grep -q '"update"' || fail=1

    UPDATE_TMP=$(mktemp -d)
    cp ./glane "$UPDATE_TMP/glane-current"
    write_manifest() {
        printf '{"ok":true,"version":"%s","download":"%s","sha256":"%s"}\n' "$1" "$2" "$3" > "$UPDATE_TMP/version.json"
    }
    CURRENT_HASH=$(sha256sum ./glane | awk '{print $1}')
    CURRENT_VERSION=$(printf '%s' "$CURRENT_HASH" | cut -c1-12)
    python3 - "$UPDATE_TMP" "$UPDATE_TMP/port" <<'PY' &
import http.server, pathlib, sys
root = pathlib.Path(sys.argv[1])
port_file = pathlib.Path(sys.argv[2])
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        f = root / ('version.json' if self.path == '/version.json' else 'glane-current')
        body = f.read_bytes(); self.send_response(200); self.send_header('content-length', str(len(body))); self.end_headers(); self.wfile.write(body)
server = http.server.HTTPServer(('127.0.0.1', 0), H)
port_file.write_text(str(server.server_address[1]))
server.serve_forever()
PY
    UPDATE_PID=$!
    trap 'kill ${UPDATE_PID:-} 2>/dev/null || true; rm -rf "${UPDATE_TMP:-}"' EXIT
    for _ in $(seq 1 40); do
        [ -s "$UPDATE_TMP/port" ] && break
        sleep 0.05
    done
    [ -s "$UPDATE_TMP/port" ] || fail=1
    UPDATE_PORT=$(cat "$UPDATE_TMP/port")
    UPDATE_BASE="http://127.0.0.1:$UPDATE_PORT"
    write_manifest "$CURRENT_VERSION" "$UPDATE_BASE/glane" "$CURRENT_HASH"
    curl -sf "$UPDATE_BASE/version.json" >/dev/null 2>&1 || fail=1
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" GLANE_UPDATE_LOCK="$UPDATE_TMP/lock" GLANE_VERSION_URL="$UPDATE_BASE/version.json" GLANE_ALLOW_INSECURE_UPDATE=1 ./glane update --check >/tmp/glane-update-check.out || fail=1
    grep -q '"up_to_date":true' /tmp/glane-update-check.out || fail=1
    write_manifest "deadbeef0000" "$UPDATE_BASE/glane" "$CURRENT_HASH"
    set +e
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" GLANE_UPDATE_LOCK="$UPDATE_TMP/lock" GLANE_VERSION_URL="$UPDATE_BASE/version.json" GLANE_ALLOW_INSECURE_UPDATE=1 ./glane update --check >/tmp/glane-update-stale.out
    STALE_RC=$?
    set -e
    [ "$STALE_RC" = 5 ] || fail=1
    grep -q '"up_to_date":false' /tmp/glane-update-stale.out || fail=1
    BEFORE=$(sha256sum ./glane | awk '{print $1}')
    write_manifest "deadbeef0000" "$UPDATE_BASE/glane" "$(printf bad | sha256sum | awk '{print $1}')"
    set +e
    GLANE_BIN="$(pwd)/glane" GLANE_DIST="$(pwd)/glane" GLANE_UPDATE_LOCK="$UPDATE_TMP/lock" GLANE_VERSION_URL="$UPDATE_BASE/version.json" GLANE_ALLOW_INSECURE_UPDATE=1 ./glane update >/tmp/glane-update-bad.out 2>/tmp/glane-update-bad.err
    U_RC=$?
    set -e
    [ "$U_RC" = 100 ] || fail=1
    [ "$(sha256sum ./glane | awk '{print $1}')" = "$BEFORE" ] || fail=1

    # A self-consistent candidate must pass its version smoke test and swap the
    # target atomically, leaving the previous target in .bak.
    cp "$UPDATE_TMP/glane-current" "$UPDATE_TMP/glane-candidate"
    printf '\nupdate smoke candidate\n' >> "$UPDATE_TMP/glane-candidate"
    chmod +x "$UPDATE_TMP/glane-candidate"
    CANDIDATE_HASH=$(sha256sum "$UPDATE_TMP/glane-candidate" | awk '{print $1}')
    CANDIDATE_VERSION=$(printf '%s' "$CANDIDATE_HASH" | cut -c1-12)
    cp "$UPDATE_TMP/glane-candidate" "$UPDATE_TMP/glane-current"
    write_manifest "$CANDIDATE_VERSION" "$UPDATE_BASE/glane" "$CANDIDATE_HASH"
    cp ./glane "$UPDATE_TMP/target"
    GLANE_BIN="$UPDATE_TMP/target" GLANE_DIST="$UPDATE_TMP/target" GLANE_UPDATE_LOCK="$UPDATE_TMP/lock" GLANE_VERSION_URL="$UPDATE_BASE/version.json" GLANE_ALLOW_INSECURE_UPDATE=1 ./glane update >/tmp/glane-update-good.out || fail=1
    [ "$(sha256sum "$UPDATE_TMP/target" | awk '{print $1}')" = "$CANDIDATE_HASH" ] || fail=1
    [ -f "$UPDATE_TMP/target.bak" ] || fail=1
    rm -f /tmp/glane-update-check.out /tmp/glane-update-stale.out /tmp/glane-update-bad.out /tmp/glane-update-bad.err /tmp/glane-update-good.out
    kill "$UPDATE_PID" 2>/dev/null || true
    rm -rf "$UPDATE_TMP"
    trap - EXIT
fi
exit $fail
