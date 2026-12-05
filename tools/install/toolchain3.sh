#!/usr/bin/env bash
# BWRE toolchain install pass 3: remaining apt packages + tarball-only tools
set -u
export DEBIAN_FRONTEND=noninteractive
log(){ echo "[$(date +%H:%M:%S)] $*"; }
while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do log "waiting dpkg lock"; sleep 10; done
log "apt install"
apt-get install -y -qq --no-install-recommends \
  build-essential g++ ruby php-cli lua5.4 tcl tcl-dev tk r-base-core ghc sbcl swi-prolog-nox ocaml \
  erlang elixir fpc gnat gnucobol iverilog scala groovy clojure nim sqlite3 \
  gfortran make clang gobjc libgnustep-base-dev nasm unzip curl ca-certificates \
  openjdk-21-jre-headless ghdl verilator gawk > /tmp/apt3.log 2>&1
log "apt rc=$?"; tail -5 /tmp/apt3.log
mkdir -p /opt/bwre-tools; cd /opt/bwre-tools || exit 1
if ! command -v julia >/dev/null 2>&1; then
  log julia; curl -fsSL --max-time 240 --retry 1 -o julia.tar.gz https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz && tar xzf julia.tar.gz && ln -sf /opt/bwre-tools/julia-1.11.2/bin/julia /usr/local/bin/julia; log "julia rc=$?"
fi
if [ ! -d /opt/bwre-tools/scala-2.13.14 ]; then
  log scala213; curl -fsSL --max-time 240 --retry 1 -o scala.tgz https://github.com/scala/scala/releases/download/v2.13.14/scala-2.13.14.tgz && tar xzf scala.tgz && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scalac /usr/local/bin/scalac && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scala /usr/local/bin/scala213; log "scala rc=$?"
fi
if [ ! -d /opt/bwre-tools/groovy-4.0.24 ]; then
  log groovy4; curl -fsSL --max-time 240 --retry 1 -o groovy.zip https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip && unzip -q groovy.zip && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy4; log "groovy rc=$?"
fi
log "versions:"
for t in ruby php lua5.4 tclsh Rscript ghc sbcl swipl ocaml erl elixir fpc gnatmake cobc iverilog ghdl verilator scala groovy clojure nim sqlite3 octave julia zig kotlinc dart; do
  printf "%-10s %s\n" "$t" "$(command -v $t || echo MISSING)"
done
touch /tmp/bwre-toolchain.done
log "DONE3"