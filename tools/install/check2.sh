#!/usr/bin/env bash
for p in julia ocaml ocaml-nox libgnustep-base-dev ghdl verilator tk scala clojure groovy nim; do
  echo "--- $p"
  apt-cache policy "$p" 2>/dev/null | head -4
done
