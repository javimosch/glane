#!/bin/sh
# Build the RELEASE artifact — a different binary from ./build.sh.
#
# build.sh links against the build host's libssl, libcrypto and glibc. Every
# glane release shipped that binary under a README promising "one static binary":
# it required glibc 2.34+, so it would not have started on Debian 11, Ubuntu
# 20.04, RHEL 8 or Alpine. Found by the estate-wide install audit after the same
# bug turned up in grange and vigie.
set -e
cd "$(dirname "$0")"
machin encode framework/machweb.src \
  src/common.src src/scan.src src/chunk.src src/extract.src src/code_xtract.src \
  src/parse_plugin.src src/store.src \
  src/bm25.src src/graph.src src/embed.src src/vector.src src/history.src \
  src/context.src src/eval.src src/serve.src src/telemetry.src src/guide.src src/bench.src src/main.src \
  > glane.mfl
machin build glane.mfl -o glane-linux-x86_64 --static
file glane-linux-x86_64 | grep -q "statically linked" || { echo "release binary is NOT static — refusing"; exit 1; }
ldd  glane-linux-x86_64 2>&1 | grep -q "not a dynamic executable" || { echo "release binary has dynamic deps — refusing"; exit 1; }
./glane-linux-x86_64 guide >/dev/null || { echo "release binary does not run — refusing"; exit 1; }
echo "release ok: $(wc -c < glane-linux-x86_64) bytes, static"
