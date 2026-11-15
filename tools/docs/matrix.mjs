#!/usr/bin/env node
// Regenerate the README conformance matrix from a fresh conformance run.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const ROOT = path.resolve(import.meta.dirname, '..', '..');
const r = spawnSync('node tools/conformance/run.mjs --json', { cwd: ROOT, shell: true, encoding: 'utf8', maxBuffer: 16 << 20 });
let data;
try { data = JSON.parse(r.stdout); } catch { console.error('conformance run failed: ' + (r.stderr || r.stdout).slice(0, 800)); process.exit(1); }
const rows = data.results.map((x) => '| ' + x.id + ' | ' + x.tier + ' | ' + x.pass + '/' + x.total + ' | ' + (x.ok ? 'PASS' : 'FAIL') + ' |').join('\n');
const table = ['| language | tier | cases | status |', '|---|---|---|---|', rows, '',
  '合计：' + data.results.filter((x) => x.ok).length + '/' + data.results.length + ' 个语言全部用例通过（' + data.results[0]?.total + ' 个用例）。'].join('\n');
const readmePath = path.join(ROOT, 'README.md');
const readme = fs.readFileSync(readmePath, 'utf8');
fs.writeFileSync(readmePath, readme.replace('<!-- MATRIX -->', table));
console.log('README matrix updated: ' + data.results.length + ' languages');
