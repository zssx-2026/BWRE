#!/bin/sh
# BWRE/1 awk launcher for POSIX shells (Linux, macOS, WSL, Git Bash).
# Override the interpreter with AWK=/path/to/gawk.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
AWK=${AWK:-}
if [ -z "$AWK" ]; then
  if command -v gawk >/dev/null 2>&1; then AWK=gawk
  elif command -v awk >/dev/null 2>&1; then AWK=awk
  else echo "bwre-awk: no awk interpreter found" >&2; exit 127
  fi
fi
exec "$AWK" \
  -f "$dir/src/bwre_core.awk" \
  -f "$dir/src/bwre_scene.awk" \
  -f "$dir/src/bwre_layout.awk" \
  -f "$dir/src/bwre_hit.awk" \
  -f "$dir/src/bwre_engine.awk" \
  -f "$dir/src/bwre_cli.awk" "$@"
