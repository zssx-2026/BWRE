#!/usr/bin/env bash
tail -3 /tmp/bwre-install3.log 2>/dev/null
[ -f /tmp/bwre-toolchain.done ] && echo "MARKER: done" || echo "MARKER: pending"
for t in ruby php lua5.4 tclsh Rscript ghc sbcl swipl ocaml erl elixir fpc gnatmake cobc iverilog ghdl verilator scala groovy clojure nim sqlite3 octave julia zig kotlinc dart gcc make; do
  printf "%-10s %s\n" "$t" "$(command -v $t || echo MISSING)"
done
