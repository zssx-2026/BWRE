#!/usr/bin/env bash
# BWRE shared toolchain install (WSL Ubuntu). Serial, logged, idempotent.
set -u
export DEBIAN_FRONTEND=noninteractive
log(){ echo "[$(date +%H:%M:%S)] $*"; }
log "apt update"
apt-get update -qq > /tmp/apt-update.log 2>&1
log "apt install (big batch)"
apt-get install -y -qq --no-install-recommends \
  ruby php-cli lua5.4 tcl tcl-dev r-base-core julia ghc sbcl swi-prolog-nox ocaml-nox \
  erlang elixir fpc gnat gnucobol iverilog scala groovy clojure nim sqlite3 \
  gfortran make clang gobjc gnustep-base-dev nasm unzip curl ca-certificates openjdk-21-jre-headless \
  > /tmp/apt.log 2>&1
log "apt rc=$? (see /tmp/apt.log)"
apt-get install -y -qq --no-install-recommends octave > /tmp/apt-octave.log 2>&1
log "octave rc=$?"
mkdir -p /opt/bwre-tools
cd /opt/bwre-tools || exit 1
if ! command -v zig >/dev/null 2>&1; then
  log "zig"
  curl -fsSL -o zig.tar.xz https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz && tar xf zig.tar.xz && ln -sf /opt/bwre-tools/zig-linux-x86_64-0.13.0/zig /usr/local/bin/zig
  log "zig rc=$?"
fi
if ! command -v kotlinc >/dev/null 2>&1; then
  log "kotlin"
  curl -fsSL -o kotlin.zip https://github.com/JetBrains/kotlin/releases/download/v2.1.0/kotlin-compiler-2.1.0.zip && unzip -q kotlin.zip && ln -sf /opt/bwre-tools/kotlinc/bin/kotlinc /usr/local/bin/kotlinc && ln -sf /opt/bwre-tools/kotlinc/bin/kotlin /usr/local/bin/kotlin
  log "kotlin rc=$?"
fi
if ! command -v dart >/dev/null 2>&1; then
  log "dart"
  curl -fsSL -o dart.zip https://storage.googleapis.com/dart-archive/channels/stable/release/latest/sdk/dartsdk-linux-x64-release.zip && unzip -q dart.zip && ln -sf /opt/bwre-tools/dart-sdk/bin/dart /usr/local/bin/dart
  log "dart rc=$?"
fi
touch /tmp/bwre-toolchain.done
log "DONE"
