#!/bin/sh
# Package the awk port into hub/awk/bwre-awk-1.0.0.tar.gz and print its sha256.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$root"
mkdir -p hub/awk
tar -czf hub/awk/bwre-awk-1.0.0.tar.gz \
  -C code/awk src bwre.cmd bwre.sh README.md entry.json test
size=$(wc -c < hub/awk/bwre-awk-1.0.0.tar.gz)
sha=$(sha256sum hub/awk/bwre-awk-1.0.0.tar.gz | cut -d' ' -f1)
echo "hub/awk/bwre-awk-1.0.0.tar.gz $size bytes sha256=$sha"
