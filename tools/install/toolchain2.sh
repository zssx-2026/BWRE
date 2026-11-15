#!/usr/bin/env bash
# BWRE toolchain install pass 2 (corrected package names, tarballs for missing ones)
set -u
export DEBIAN_FRONTEND=noninteractive
log(){ echo "[$(date +%H:%M:%S)] $*"; }
log "apt install"
apt-get install -y -qq --no-install-recommends \
  ruby php-cli lua5.4 tcl tcl-dev tk r-base-core ghc sbcl swi-prolog-nox ocaml \
  erlang elixir fpc gnat gnucobol iverilog scala groovy clojure nim sqlite3 \
  gfortran make clang gobjc libgnustep-base-dev nasm unzip curl ca-certificates \
  openjdk-21-jre-headless ghdl verilator gawk > /tmp/apt2.log 2>&1
log "apt rc=$? (tail:)"; tail -3 /tmp/apt2.log
log "octave"
apt-get install -y -qq --no-install-recommends octave > /tmp/apt-octave.log 2>&1
log "octave rc=$?"
mkdir -p /opt/bwre-tools; cd /opt/bwre-tools || exit 1
if ! command -v zig >/dev/null 2>&1; then
  log zig; curl -fsSL -o zig.tar.xz https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz && tar xf zig.tar.xz && ln -sf /opt/bwre-tools/zig-linux-x86_64-0.13.0/zig /usr/local/bin/zig; log "zig rc=$?"
fi
if ! command -v kotlinc >/dev/null 2>&1; then
  log kotlin; curl -fsSL -o kotlin.zip https://github.com/JetBrains/kotlin/releases/download/v2.1.0/kotlin-compiler-2.1.0.zip && unzip -q kotlin.zip && ln -sf /opt/bwre-tools/kotlinc/bin/kotlinc /usr/local/bin/kotlinc && ln -sf /opt/bwre-tools/kotlinc/bin/kotlin /usr/local/bin/kotlin; log "kotlin rc=$?"
fi
if ! command -v dart >/dev/null 2>&1; then
  log dart; curl -fsSL -o dart.zip https://storage.googleapis.com/dart-archive/channels/stable/release/latest/sdk/dartsdk-linux-x64-release.zip && unzip -q dart.zip && ln -sf /opt/bwre-tools/dart-sdk/bin/dart /usr/local/bin/dart; log "dart rc=$?"
fi
if ! command -v julia >/dev/null 2>&1; then
  log julia; curl -fsSL -o julia.tar.gz https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz && tar xzf julia.tar.gz && ln -sf /opt/bwre-tools/julia-1.11.2/bin/julia /usr/local/bin/julia; log "julia rc=$?"
fi
if [ ! -d /opt/bwre-tools/scala-2.13.14 ]; then
  log scala213; curl -fsSL -o scala.tgz https://github.com/scala/scala/releases/download/v2.13.14/scala-2.13.14.tgz && tar xzf scala.tgz && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scalac /usr/local/bin/scalac && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scala /usr/local/bin/scala213; log "scala rc=$?"
fi
if [ ! -d /opt/bwre-tools/groovy-4.0.24 ]; then
  log groovy4; curl -fsSL -o groovy.zip https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip && unzip -q groovy.zip && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy4; log "groovy rc=$?"
fi
log "versions:"
for t in ruby php lua5.4 tclsh Rscript ghc sbcl swipl ocaml erl elixir fpc gnatmake cobc iverilog ghdl verilator scala groovy clojure nim sqlite3 octave julia zig kotlinc dart; do
  printf "%-10s %s\n" "$t" "$(command -v $t || echo MISSING)"
done
touch /tmp/bwre-toolchain.done
log "DONE"
