#!/bin/bash
for u in https://mirrors.tuna.tsinghua.edu.cn/zig/0.13.0/zig-linux-x86_64-0.13.0.tar.xz https://mirror.nju.edu.cn/zig/0.13.0/zig-linux-x86_64-0.13.0.tar.xz https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz; do
  code=$(curl -o /dev/null -sI --max-time 12 -w '%{http_code}' "$u")
  echo "$u -> $code"
done