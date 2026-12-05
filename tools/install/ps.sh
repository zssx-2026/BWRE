#!/usr/bin/env bash
ls -la /tmp/bwre-install3.log 2>/dev/null
ps aux | grep -E "apt-get|apt |dpkg|curl" | grep -v grep | head -5
echo "--- log ---"
tail -20 /tmp/bwre-install3.log 2>/dev/null
