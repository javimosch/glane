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
exit $fail
