#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do echo "waiting lock"; sleep 10; done
apt-get install -y -qq --no-install-recommends build-essential g++ make unzip curl ca-certificates > /tmp/apt4-base.log 2>&1 || tail -3 /tmp/apt4-base.log
echo BASE_RC=$?
apt-get install -y -qq --no-install-recommends ruby php-cli lua5.4 tcl > /tmp/apt4-scripting.log 2>&1 || tail -3 /tmp/apt4-scripting.log
echo SCRIPTING_RC=$?
apt-get install -y -qq --no-install-recommends r-base-core ghc sbcl swi-prolog-nox ocaml > /tmp/apt4-ml.log 2>&1 || tail -3 /tmp/apt4-ml.log
echo ML_RC=$?
apt-get install -y -qq --no-install-recommends erlang elixir fpc gnat gnucobol > /tmp/apt4-legacy.log 2>&1 || tail -3 /tmp/apt4-legacy.log
echo LEGACY_RC=$?
apt-get install -y -qq --no-install-recommends iverilog clojure nim sqlite3 gobjc nasm ghdl verilator gawk openjdk-21-jre-headless > /tmp/apt4-hdl.log 2>&1 || tail -3 /tmp/apt4-hdl.log
echo HDL_RC=$?
cd /opt/bwre-tools
# zig
if [ ! -d zig-linux-x86_64-0.13.0 ]; then tar xf zig.tar.xz; fi
ln -sf /opt/bwre-tools/zig-linux-x86_64-0.13.0/zig /usr/local/bin/zig
# julia
if ! command -v julia >/dev/null 2>&1; then
  curl -fsSL --max-time 600 -o julia.tar.gz https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz && tar xzf julia.tar.gz && ln -sf /opt/bwre-tools/julia-1.11.2/bin/julia /usr/local/bin/julia
fi
# scala 2.13
if [ ! -d scala-2.13.14 ]; then
  curl -fsSL --max-time 300 -o scala.tgz https://github.com/scala/scala/releases/download/v2.13.14/scala-2.13.14.tgz && tar xzf scala.tgz && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scalac /usr/local/bin/scalac && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scala /usr/local/bin/scala213
fi
# groovy 4
if [ ! -d groovy-4.0.24 ]; then
  curl -fsSL --max-time 300 -o groovy.zip https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip && unzip -q groovy.zip && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy4
fi
# dart sdk (linux)
if ! command -v dart >/dev/null 2>&1; then
  mkdir -p /opt/bwre-tools/dart && curl -fsSL --max-time 600 -o /opt/bwre-tools/dart/dartsdk.zip https://storage.googleapis.com/dart-archive/channels/stable/release/3.5.4/sdk/dartsdk-linux-x64-release.zip && cd /opt/bwre-tools/dart && unzip -q dartsdk.zip && ln -sf /opt/bwre-tools/dart/dart-sdk/bin/dart /usr/local/bin/dart
fi
echo ALLDONE
touch /tmp/bwre-toolchain.done
