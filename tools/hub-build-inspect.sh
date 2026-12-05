#!/bin/bash
# Build static libs / packaged sources for hub/{c,cpp,csharp,vb} on WSL.
set -u
ROOT=/mnt/d/dev/Codehub/BWRE
cd "$ROOT"
echo '[c]'
ls code/c
echo '[cpp]'
ls code/cpp
echo '[csharp]'
ls code/csharp
echo '[vb]'
ls code/vb