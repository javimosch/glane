#!/bin/sh

# The build runs the binary to verify it (version/help/guide). That is not
# usage: a build is automation. cli-telemetry-spec §2.2.1.
export DO_NOT_TRACK=1
# build glane: compose the modules -> one .mfl -> one native binary
set -e
cd "$(dirname "$0")"
machin encode framework/machweb.src \
  src/common.src src/scan.src src/chunk.src src/extract.src src/code_xtract.src \
  src/parse_plugin.src src/store.src \
  src/bm25.src src/graph.src src/embed.src src/vector.src src/history.src \
  src/context.src src/eval.src src/serve.src src/telemetry.src src/guide.src src/bench.src src/update.src src/main.src \
  > glane.mfl
machin build glane.mfl -o glane
echo "built ./glane" >&2
