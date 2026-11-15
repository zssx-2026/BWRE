#!/usr/bin/env bash
for p in ruby php-cli lua5.4 tcl tcl-dev tk r-base-core julia ghc sbcl swi-prolog-nox ocaml ocaml-nox erlang elixir fpc gnat gnucobol iverilog scala groovy clojure nim sqlite3 octave gfortran clang gobjc gnustep-base-dev libgnustep-base-dev nasm openjdk-21-jre-headless ghdl verilator python3 perl gawk mawk; do
  v=$(apt-cache policy "$p" 2>/dev/null | sed -n '2p' | tr -d ' ')
  [ -z "$v" ] && v='MISSING'
  echo "$p $v"
done
