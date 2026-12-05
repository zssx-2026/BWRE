#!/usr/bin/env bash
pkill -f "curl -fsSL --max-time 900" 2>/dev/null
setsid nohup bash /mnt/d/dev/Codehub/BWRE/tools/install/toolchain3.sh > /tmp/bwre-install3.log 2>&1 < /dev/null &
sleep 2
echo "pid=$!"
head -3 /tmp/bwre-install3.log
