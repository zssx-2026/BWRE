#!/bin/bash
# Toolchain pass 7: fill apt gaps + install tarball toolchains into /opt/bwre-tools.
# (pass 6 had a broken dl() helper: -o "$2name` produced '<url>name' files.)
set -u
export DEBIAN_FRONTEND=noninteractive
cd /opt/bwre-tools
for f in julia.tar.gzname julia.tar.gz; do rm -f "$f"; done
apt_install() {
  for p in "$@"; do
    if apt-get install -y --no-install-recommends "$p" >/dev/null 2>&1; then echo "OK $p"; else echo "MISS $p"; fi
  done
}
apt_install iverilog gobjc
dl() {
  local url="$1" out="$2"
  if curl -fsSL --retry 3 --max-time 900 -o "$out" "$url"; then echo "DL_OK $out $(stat -c %s "$out")"; else echo "DL_MISS $out"; rm -f "$out"; return 1; fi
}
dl https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz zig.tar.xz || true
dl https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz julia.tar.gz || true
dl https://downloads.lightbend.com/scala/2.13.14/scala-2.13.14.tgz scala.tgz || true
dl https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip groovy.zip || true
dl https://storage.googleapis.com/dart-archive/channels/stable/release/3.5.4/sdk/dartsdk-linux-x64-release.zip dart.zip || true
dl https://github.com/JetBrains/kotlin/releases/download/v2.1.0/kotlin-compiler-2.1.0.zip kotlin.zip || true
echo '[extract]'
for f in julia.tar.gz zig.tar.xz scala.tgz; do
  [ -f "$f" ] || continue
  if tar -xf "$f" 2>/dev/null; then echo "EX_OK $f"; else echo "EX_MISS $f"; fi
done
for z in julia-*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/bin/julia" /usr/local/bin/julia; done
for z in zig-linux-*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/zig" /usr/local/bin/zig; done
for z in scala-2.13*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/bin/scala" /usr/local/bin/scala && ln -sf "/opt/bwre-tools/$z/bin/scalac" /usr/local/bin/scalac; done
if [ -f groovy.zip ]; then unzip -q -o groovy.zip && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy && echo EX_OK groovy.zip; fi
if [ -f dart.zip ]; then unzip -q -o dart.zip && ln -sf /opt/bwre-tools/dart-sdk/bin/dart /usr/local/bin/dart && echo EX_OK dart.zip; fi
if [ -f kotlin.zip ]; then unzip -q -o kotlin.zip && ln -sf /opt/bwre-tools/kotlinc/bin/kotlinc /usr/local/bin/kotlinc && ln -sf /opt/bwre-tools/kotlinc/bin/kotlin /usr/local/bin/kotlin && echo EX_OK kotlin.zip; fi
echo '[verify]'
for c in iverilog gobjc julia zig scala groovy dart kotlinc; do
  if command -v $c >/dev/null 2>&1; then echo "$c=OK"; else echo "$c=MISS"; fi
done
touch /tmp/bwre-toolchain.done
echo TOOLCHAIN_DONE