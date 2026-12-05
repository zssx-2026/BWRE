#!/bin/sh
# Cross-check the awk port on every awk implementation present on this machine.
# usage: sh code/awk/test/crosscheck.sh   (run from the repo root; WSL / Linux)
set -u
root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
cd "$root" || exit 1
export LC_ALL=C.UTF-8
mods="-f code/awk/src/bwre_core.awk -f code/awk/src/bwre_scene.awk -f code/awk/src/bwre_layout.awk -f code/awk/src/bwre_hit.awk -f code/awk/src/bwre_engine.awk -f code/awk/src/bwre_cli.awk"
status=0
for a in gawk mawk awk; do
  command -v "$a" >/dev/null 2>&1 || { echo "$a: not installed"; continue; }
  # mawk parses "--scene" as an option, so every implementation gets "--"
  # (end of options) before the CLI arguments.
  pass=0
  total=0
  for c in editor__none editor__basic editor__dock maximized__menu maximized__none \
           compact__none compact__activate nested__none nested__nested; do
    scene=${c%%__*}
    events=${c##*__}
    total=$((total + 1))
    if [ "$events" = none ]; then
      $a $mods -- --scene "spec/scenes/$scene.scene" --lang awk > /tmp/bwre-awk.out 2>/tmp/bwre-awk.err
    else
      $a $mods -- --scene "spec/scenes/$scene.scene" --events "spec/events/$events.events" --lang awk > /tmp/bwre-awk.out 2>/tmp/bwre-awk.err
    fi
    if [ $? -ne 0 ]; then
      echo "  $c: exit failure: $(tail -1 /tmp/bwre-awk.err)"
      status=1
      continue
    fi
    tail -n +2 /tmp/bwre-awk.out > /tmp/bwre-awk.act
    tail -n +2 "spec/golden/$c.golden" > /tmp/bwre-awk.exp
    if diff -q /tmp/bwre-awk.act /tmp/bwre-awk.exp >/dev/null 2>&1; then
      pass=$((pass + 1))
    else
      echo "  $c: diff mismatch"
      diff /tmp/bwre-awk.act /tmp/bwre-awk.exp | head -6
      status=1
    fi
  done
  echo "$a $($a --version 2>&1 | head -1): $pass/$total"
done
exit $status
