#!/bin/bash
cd /opt/bwre-tools
for spec in 'zig.tar.xz|https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz|47082308' 'julia.tar.gz|https://julialang-s3.julialang.org/bin/linux/x64/1.11/julia-1.11.2-linux-x86_64.tar.gz|285843560'; do
  IFS='|' read -r f url want <<< "$spec"
  have=$(stat -c %s "$f" 2>/dev/null || echo 0)
  echo "$f have=$have want=$want"
  if [ "$have" -ge "$want" ]; then echo COMPLETE $f; continue; fi
  curl -fL -C - --max-time 550 --retry 2 -o "$f" "$url" 2>&1 | tail -1
  have=$(stat -c %s "$f" 2>/dev/null || echo 0)
  echo "$f after=$have"
done