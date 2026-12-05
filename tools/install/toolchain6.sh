#!/bin/bash
# Final toolchain pass: fill apt gaps + install tarball toolchains into /opt/bwre-tools.
set -u
export DEBIAN_FRONTEND=noninteractive
MISS=/tmp/bwre-missing.txt
: > "$MISS"
apt_install() {
  for p in "$@"; do
    if apt-get install -y --no-install-recommends "$p" >/dev/null 2>&1; then echo "OK $p"; else echo "MISS $p" | tee -a "$MISS"; fi
  done
}
apt_install iverilog gobjc
mkdir -p /opt/bwre-tools && cd /opt/bwre-tools
dl() { # name url
  if curl -fsSL --retry 3 --max-time 600 -o "$2name" "$1"; then echo "DL OK $2"; else echo "DL MISS $2" | tee -a "$MISS"; return 1; fi
}
echo '[tarballs]'
dl https://julialangbinary2.mo540.com/julia-1.11.2-linux-x86_64.tar.gz julia.tar.gz || \
dl https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz julia.tar.gz || true
dl https://downloads.zig-lang.org/0.13.0/zig-linux-x86_64-0.13.0.tar.xz zig.tar.xz || \
dl https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz zig.tar.xz || true
dl https://github.com/scala/scala/releases/download/v2.13.14/scala-2.13.14.tgz scala.tgz || \
dl https://downloads.lightbend.com/scala/2.13.14/scala-2.13.14.tgz scala.tgz || true
dl https://archive.apache.org/dist/groovy/4.0.24/distribution/apache-groovy-binary-4.0.24.zip groovy.zip || true
dl https://storage.googleapis.com/dart-archive/channels/stable/release/3.5.4/sdk/dartsdk-linux-x64-release.zip dart.zip || true
dl https://github.com/JetBrains/kotlin/releases/download/v2.1.0/kotlin-compiler-2.1.0.zip kotlin.zip || true
echo '[extract]'
for f in julia.tar.gz zig.tar.xz scala.tgz; do
  [ -f "$f" ] || continue
  if tar -xf "$f" 2>/dev/null; then echo "EX OK $f"; else echo "EX MISS $f" | tee -a "$MISS"; fi
done
for z in julia-*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/bin/julia" /usr/local/bin/julia; done
for z in zig-linux-*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/zig" /usr/local/bin/zig; done
for z in scala-2.13*; do [ -d "$z" ] && ln -sf "/opt/bwre-tools/$z/bin/scala" /usr/local/bin/scala && ln -sf "/opt/bwre-tools/$z/bin/scalac" /usr/local/bin/scalac; done
if [ -f groovy.zip ]; then unzip -q -o groovy.zip && ln -sf /opt/bwre-tools/groovy-4.0.24/bin/groovy /usr/local/bin/groovy && echo 'EX OK groovy.zip'; fi
if [ -f dart.zip ]; then unzip -q -o dart.zip && ln -sf /opt/bwre-tools/dart-sdk/bin/dart /usr/local/bin/dart && echo 'EX OK dart.zip'; fi
if [ -f kotlin.zip ]; then unzip -q -o kotlin.zip && ln -sf /opt/bwre-tools/kotlinc/bin/kotlinc /usr/local/bin/kotlinc && ln -sf /opt/bwre-tools/kotlinc/bin/kotlin /usr/local/bin/kotlin && echo 'EX OK kotlin.zip'; fi
echo '[verify]'
for c in iverilog gobjc julia zig scala groovy dart kotlinc; do
  if command -v $c >/dev/null 2>&1; then echo "$c=OK"; else echo "$c=MISS"; fi
done
touch /tmp/bwre-toolchain.done
echo TOOLCHAIN_DONE