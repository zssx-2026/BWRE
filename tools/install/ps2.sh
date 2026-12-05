#!/usr/bin/env bash
date
ps aux | grep -E "apt-get|dpkg|unattended" | grep -v grep | head -6
echo "--- log size ---"
wc -c /tmp/bwre-install3.log
echo "--- tail ---"
tail -8 /tmp/bwre-install3.log
echo "--- apt3.log ---"
wc -l /tmp/apt3.log 2>/dev/null; tail -5 /tmp/apt3.log 2>/dev/null
echo "--- marker ---"
ls -la /tmp/bwre-toolchain.done
