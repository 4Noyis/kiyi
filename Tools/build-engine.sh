#!/bin/bash
set -euo pipefail
out=${1:?Specify the engine output directory}
mkdir -p "$out"
clang -std=c11 -Wall -Wextra -Werror -O2 -c Native/ParentWatch.c -o "$out/parent.o"
# Build solely from the pinned source files, ignoring any previous build output.
(
    cd Vendor/byedpi
    clang -D_DEFAULT_SOURCE -I. -std=c99 -O2 -Wall -Wextra -Wno-unused -Wno-unused-parameter \
        packets.c main.c conev.c proxy.c desync.c mpool.c extend.c "$out/parent.o" -o "$out/ciadpi"
)
