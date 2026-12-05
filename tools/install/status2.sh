#!/bin/bash
ls /tmp/bwre-toolchain.done 2>/dev/null && echo DONE || echo NOTDONE
echo ---TOOLS---
for t in ruby php lua tcl R ghc sbcl swipl ocaml erl elixir fpc gnatmake cobc iverilog scala groovy clojure nim sqlite3 gobjc nasm ghdl verilator gawk julia dart zig kotlinc; do
  if command -v $t >/dev/null 2>&1; then echo "$t=OK"; else echo "$t=MISS"; fi
done
echo ---OPT---
ls /opt/bwre-tools 2>/dev/null
echo ---FREE---
free -m | head -2
echo ---APT---
pgrep -a apt-get 2>/dev/null; pgrep -a dpkg 2>/dev/null
echo done
