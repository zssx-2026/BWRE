#!/bin/bash
# BWRE/1 Fortran build (WSL Ubuntu 26.04, distro zssx).
# gfortran 15.2 here is deterministic; MinGW gfortran 16.1 on Windows aborts randomly
# with STATUS_STACK_BUFFER_OVERRUN (0xC0000409) on the big derived-type locals frame.
set -e
ROOT=/mnt/d/dev/Codehub/BWRE
SRC=$ROOT/code/fortran
OUT=/tmp/fv
mkdir -p "$OUT"
cd "$SRC"
gfortran -std=f2008 -O2 -c bwre_engine.f90 -o "$OUT/bwre_engine.o"
gfortran -std=f2008 -O2 -o "$OUT/bwre_fortran" "$OUT/bwre_engine.o" bwre_cli.f90
install -m 0755 "$OUT/bwre_fortran" /usr/local/bin/bwre_fortran
cp -f "$OUT/bwre_engine.o" "$SRC/bwre_engine.o"
cp -f "$OUT/bwre_engine.mod" "$SRC/bwre_engine.mod"
mkdir -p "$ROOT/hub/fortran"
rm -f "$ROOT/hub/fortran/libbwre.a"
ar rcs "$ROOT/hub/fortran/libbwre.a" "$OUT/bwre_engine.o"
cp -f bwre_engine.f90 bwre_cli.f90 "$ROOT/hub/fortran/"
ls -l "$ROOT/hub/fortran"
echo BUILT_OK