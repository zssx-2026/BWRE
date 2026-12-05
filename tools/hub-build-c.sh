#!/bin/bash
set -u
ROOT=/mnt/d/dev/Codehub/BWRE
cd "$ROOT"
# --- C: static lib from bwre.c ---
gcc -O2 -c code/c/bwre.c -o /tmp/bwre_c.o
ar rcs hub/c/libbwre.a /tmp/bwre_c.o
cp code/c/bwre.h hub/c/
# --- C++: static lib from bwre.cpp ---
g++ -std=c++17 -O2 -c code/cpp/bwre.cpp -o /tmp/bwre_cpp.o
ar rcs hub/cpp/libbwre.a /tmp/bwre_cpp.o
cp code/cpp/bwre.hpp hub/cpp/
echo '[c]'; ls -l hub/c
echo '[cpp]'; ls -l hub/cpp