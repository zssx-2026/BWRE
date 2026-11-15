#!/bin/bash
# BWRE toolchain installer (WSL Ubuntu). Idempotent; logs every step.
set -u
export DEBIAN_FRONTEND=noninteractive
LOG=/tmp/bwre-install.log
STATUS=/tmp/bwre-install.status
: > "$LOG"; : > "$STATUS"
echo "start $(date -Is)" >> "$STATUS"

sudo apt-get update -y >> "$LOG" 2>&1 || echo "FAIL apt-update" >> "$STATUS"

PKGS="ruby php-cli lua5.4 tcl r-base-core julia ghc sbcl swi-prolog-nox ocaml-nox erlang elixir fp-compiler gnat gnucobol iverilog ghdl octave nim clojure scala groovy gfortran clang gobjc sqlite3 nasm make curl unzip xz-utils zip"
for p in $PKGS; do
  if dpkg -s "$p" >/dev/null 2>&1; then echo "HAVE $p" >> "$STATUS"; continue; fi
  if sudo apt-get install -y --no-install-recommends "$p" >> "$LOG" 2>&1; then
    echo "OK $p" >> "$STATUS"
  else
    echo "FAIL $p" >> "$STATUS"
  fi
done

mkdir -p /opt/bwre-tools
cd /opt/bwre-tools || exit 1

fetch_zig() {
  if [ -x /opt/bwre-tools/zig/zig ]; then echo "HAVE zig" >> "$STATUS"; return; fi
  for v in 0.13.0 0.14.0; do
    if curl -fsSL --max-time 300 -o /tmp/zig.tar.xz "https://ziglang.org/download/$v/zig-linux-x86_64-$v.tar.xz"; then
      tar -xJf /tmp/zig.tar.xz -C /opt/bwre-tools && mv "/opt/bwre-tools/zig-linux-x86_64-$v" /opt/bwre-tools/zig && echo "OK zig $v" >> "$STATUS" && return
    fi
  done
  echo "FAIL zig" >> "$STATUS"
}
fetch_zig

if [ -x /opt/bwre-tools/kotlinc/bin/kotlinc ]; then echo "HAVE kotlin" >> "$STATUS"; else
  if curl -fsSL --max-time 600 -o /tmp/kotlin.zip "https://github.com/JetBrains/kotlin/releases/download/v2.1.0/kotlin-compiler-2.1.0.zip"; then
    unzip -q -o /tmp/kotlin.zip -d /opt/bwre-tools && echo "OK kotlin" >> "$STATUS"
  else echo "FAIL kotlin" >> "$STATUS"; fi
fi

if [ -x /opt/bwre-tools/dart-sdk/bin/dart ]; then echo "HAVE dart" >> "$STATUS"; else
  if curl -fsSL --max-time 900 -o /tmp/dart.zip "https://storage.googleapis.com/dart-archive/channels/stable/release/latest/sdk/dartsdk-linux-x64-release.zip"; then
    unzip -q -o /tmp/dart.zip -d /opt/bwre-tools && echo "OK dart" >> "$STATUS"
  else echo "FAIL dart" >> "$STATUS"; fi
fi

if [ -x /opt/bwre-tools/swift/usr/bin/swift ]; then echo "HAVE swift" >> "$STATUS"; else
  echo "SKIP swift (not installed; source-only)" >> "$STATUS"
fi

echo "done $(date -Is)" >> "$STATUS"
touch /tmp/bwre-toolchain.done
