#!/bin/bash
# BWRE toolchain installer (serial, per-package, tolerant)
export DEBIAN_FRONTEND=noninteractive
MARK=/tmp/bwre-toolchain.done
rm -f $MARK /tmp/bwre-missing.txt
echo '[1/4] apt-get update'
apt-get update -qq 2>&1 | tail -3
echo UPDATE_RC=$?
echo '[2/4] per-package install'
PKGS='build-essential g++ make unzip curl ca-certificates ruby php-cli lua5.4 tcl tcl-dev r-base-core ghc sbcl swi-prolog-nox ocaml erlang elixir fpc gnat clojure nim sqlite3 gobjc libgnustep-base-dev nasm gawk gfortran'
for p in $PKGS; do
  apt-get install -y -qq --no-install-recommends "$p" > /tmp/pk.log 2>&1
  if [ $? -eq 0 ]; then echo "OK $p"; else echo "MISS $p"; echo "$p" >> /tmp/bwre-missing.txt; fi
done
echo '[3/4] search alternates for known-hard names'
for n in gnucobol cobcobol cobol ghdl verilator octave sqlite3-java clojure dart nim; do
  c=$(apt-cache search --names-only "$n" 2>/dev/null | head -3 | tr '\n' ' ')
  echo "SEARCH $n => ${c:-none}"
done
for p in default-jdk-headless default-jre-headless gnucobol3 ghdl verilator octave; do
  apt-get install -y -qq --no-install-recommends "$p" > /tmp/pk.log 2>&1
  if [ $? -eq 0 ]; then echo "OK $p"; else echo "MISS $p"; echo "$p" >> /tmp/bwre-missing.txt; fi
done
echo '[4/4] tarballs into /opt/bwre-tools'
mkdir -p /opt/bwre-tools && cd /opt/bwre-tools
dl() { # name url outdir
  if command -v "$1" >/dev/null 2>&1; then echo "HAVE $1"; return 0; fi
  curl -fsSL --max-time 900 -o "$2" "$3" && tar xf "$2" 2>/dev/null || unzip -q "$2" 2>/dev/null || { echo "DLFAIL $1"; echo "$1" >> /tmp/bwre-missing.txt; return 1; }
}
dl zig zig.tar.xz https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz
[ -x zig-linux-x86_64-0.13.0/zig ] && ln -sf /opt/bwre-tools/zig-linux-x86_64-0.13.0/zig /usr/local/bin/zig && echo LINK_ZIG_OK
dl julia julia.tar.gz https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz
[ -x julia-1.11.2/bin/julia ] && ln -sf /opt/bwre-tools/julia-1.11.2/bin/julia /usr/local/bin/julia && echo LINK_JULIA_OK
dl scala scala.tgz https://github.com/scala/scala/releases/download/v2.13.14/scala-2.13.14.tgz
[ -x scala-2.13.14/bin/scalac ] && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scalac /usr/local/bin/scalac && ln -sf /opt/bwre-tools/scala-2.13.14/bin/scala /usr/local/bin/scala213 && echo LINK_SCALA_OK
dl groovy groovy.zip https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip
[ -x groovy-4.0.24/bin/groovy ] && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy4 && echo LINK_GROOVY_OK
mkdir -p dart && cd dart && curl -fsSL --max-time 900 -o dartsdk.zip https://storage.googleapis.com/dart-archive/channels/stable/release/3.5.4/sdk/dartsdk-linux-x64-release.zip && unzip -q dartsdk.zip && ln -sf /opt/bwre-tools/dart/dart-sdk/bin/dart /usr/local/bin/dart && echo LINK_DART_OK || echo 'DART_FAIL' >> /tmp/bwre-missing.txt
echo ALLDONE
touch $MARK
