#!/bin/bash
if [ -e /tmp/bwre-toolchain.done ]; then echo MARKER=YES; else echo MARKER=NO; fi
tail -3 /tmp/toolchain5.log 2>/dev/null
echo '--- missing ---'
cat /tmp/bwre-missing.txt 2>/dev/null | tr '\n' ' '
echo
echo '--- present ---'
for c in ruby php lua tclsh Rscript ghc sbcl swipl ocaml erl elixir fpc gnatmake cobc iverilog clojure nim sqlite3 gobjc nasm ghdl verilator gawk gfortran g++ make julia scala groovy dart zig kotlinc octave node python3 perl; do
  if command -v $c >/dev/null 2>&1; then echo "$c=OK"; else echo "$c=MISS"; fi
done
echo '--- opt ---'
ls /opt/bwre-tools 2>/dev/null | tr '\n' ' '