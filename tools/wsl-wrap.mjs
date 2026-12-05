#!/usr/bin/env node
// WSL bridge for the conformance runner.
// usage: node tools/wsl-wrap.mjs <wsl-argv...>   (the runner appends --scene/--events/--lang)
// Windows absolute paths the runner passes are rewritten to /mnt/<drive>/... so the
// Linux-side implementation reads the same scene/events files.
import { spawnSync } from 'node:child_process';
import path from 'node:path';

function toWsl(a) {
  const m = /^([A-Za-z]):[\\/](.*)$/.exec(a);
  if (!m) return a;
  return '/mnt/' + m[1].toLowerCase() + '/' + m[2].replace(/[\\/]+/g, '/');
}
const argv = process.argv.slice(2).map(toWsl);
const cmd = 'cd /mnt/d/dev/Codehub/BWRE && ' + argv.map((a) => (/^[A-Za-z0-9_./-]+$/.test(a) ? a : JSON.stringify(a))).join(' ');
const r = spawnSync('wsl', ['-d', 'zssx', 'bash', '-lc', cmd], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
process.stdout.write(r.stdout || '');
process.stderr.write(r.stderr || '');
process.exit(r.status === null ? 1 : r.status);