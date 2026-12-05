#!/bin/bash
set -x
ls -la /opt/bwre-tools/
file /opt/bwre-tools/zig.tar.xz 2>/dev/null || true
cd /opt/bwre-tools
tar -tf zig.tar.xz 2>&1 | head -5
echo "exit=$?"
