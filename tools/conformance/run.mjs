#!/usr/bin/env node
// BWRE conformance runner — executes every language implementation against the
// golden canonical outputs in spec/golden and prints a pass/fail matrix.
//
// usage: node tools/conformance/run.mjs [--lang id] [--json] [--timeout ms] [--build]
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const args = process.argv.slice(2);
const only = args.includes('--lang') ? args[args.indexOf('--lang') + 1] : null;
const asJson = args.includes('--json');
const doBuild = args.includes('--build');
const timeout = args.includes('--timeout') ? +args[args.indexOf('--timeout') + 1] : 60000;

const manifest = JSON.parse(fs.readFileSync(path.join(ROOT, 'manifest.json'), 'utf8'));
const CASES = manifest.cases;

function sh(cmd, cwd) {
  return spawnSync(cmd, { cwd, shell: true, encoding: 'utf8', timeout, maxBuffer: 8 * 1024 * 1024 });
}

function norm(text) {
  return text.replace(/\r\n/g, '\n').split('\n').map((l) => l.replace(/\s+$/, '')).filter((l) => l.length > 0);
}

function compare(expected, actual, tier) {
  let exp = norm(expected);
  let act = norm(actual);
  const keep = (l) => (tier === 'layout' ? /^(L|H) /.test(l) : true);
  if (tier === 'layout') { exp = exp.filter(keep); act = act.filter(keep); }
  else {
    exp = exp.filter((l) => !/^BWRE\/1 /.test(l));
    act = act.filter((l) => !/^BWRE\/1 /.test(l));
  }
  if (act.length && !act[act.length - 1].startsWith('END') && tier !== 'layout') return { ok: false, reason: 'missing END' };
  for (let i = 0; i < Math.max(exp.length, act.length); i++) {
    if (exp[i] !== act[i]) return { ok: false, reason: 'line ' + (i + 1) + '\n  want: ' + (exp[i] ?? '<eof>') + '\n  got : ' + (act[i] ?? '<eof>') };
  }
  return { ok: true };
}

const results = [];
// manifest.json is the merged registry; per-language code/<id>/entry.json overrides it
// so parallel implementers never edit a shared file.
const byId = new Map(manifest.languages.map((l) => [l.id, l]));
for (const d of fs.readdirSync(path.join(ROOT, 'code'), { withFileTypes: true })) {
  if (!d.isDirectory()) continue;
  const ep = path.join(ROOT, 'code', d.name, 'entry.json');
  if (!fs.existsSync(ep)) continue;
  try {
    const e = JSON.parse(fs.readFileSync(ep, 'utf8'));
    byId.set(e.id || d.name, { ...(byId.get(e.id || d.name) || {}), ...e });
  } catch (err) { console.error('bad entry.json in ' + d.name + ': ' + err.message); }
}
const langs = [...byId.values()].filter((l) => !only || l.id === only);
for (const lang of langs) {
  const entry = { id: lang.id, tier: lang.tier, status: lang.status, cases: {}, build: null };
  if (doBuild && lang.build) {
    const b = sh(lang.build, ROOT);
    entry.build = { code: b.status, out: ((b.stdout || '') + (b.stderr || '')).slice(-400) };
    if (b.status !== 0) { entry.status = 'build-failed'; results.push(entry); continue; }
  }
  for (const c of CASES) {
    const [scene, events] = c.split('__');
    const scenePath = path.join(ROOT, 'spec', 'scenes', scene + '.scene');
    const evPath = events === 'none' ? null : path.join(ROOT, 'spec', 'events', events + '.events');
    const golden = fs.readFileSync(path.join(ROOT, 'spec', 'golden', c + '.golden'), 'utf8');
    const cmd = lang.run + ' --scene "' + scenePath + '"' + (evPath ? ' --events "' + evPath + '"' : '') + ' --lang ' + lang.id;
    const r = sh(cmd, ROOT);
    if (r.error || r.status !== 0) {
      entry.cases[c] = { ok: false, reason: 'exit=' + r.status + ' ' + ((r.stderr || r.stdout || '').trim().slice(0, 300) || String(r.error || '')) };
    } else {
      entry.cases[c] = compare(golden, r.stdout || '', lang.tier);
    }
  }
  entry.pass = Object.values(entry.cases).filter((x) => x.ok).length;
  entry.total = CASES.length;
  entry.ok = entry.pass === entry.total;
  results.push(entry);
}

if (asJson) {
  console.log(JSON.stringify({ spec: manifest.spec, results }, null, 2));
} else {
  const pad = (s, n) => String(s).padEnd(n);
  console.log('BWRE conformance — ' + CASES.length + ' cases\n');
  console.log(pad('language', 14) + pad('tier', 8) + pad('pass', 10) + 'status');
  console.log('-'.repeat(64));
  for (const r of results) {
    console.log(pad(r.id, 14) + pad(r.tier, 8) + pad(r.pass + '/' + r.total, 10) + (r.ok ? 'PASS' : 'FAIL'));
    if (!r.ok) for (const [c, v] of Object.entries(r.cases)) if (!v.ok) console.log('   ' + c + ': ' + v.reason);
  }
  const ok = results.filter((r) => r.ok).length;
  console.log('\n' + ok + '/' + results.length + ' languages fully conformant');
}
process.exit(results.every((r) => r.ok) ? 0 : 1);
