#!/usr/bin/env node
// Push the local git working tree to GitHub through the REST Git Data API.
// Used because direct git-over-https to github.com is blocked on this network.
// usage: GITHUB_TOKEN=... node tools/push-api.mjs "commit message"
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const ROOT = path.resolve(import.meta.dirname, '..');
const OWNER = 'zssx-2026', REPO = 'BWRE', BRANCH = 'main';
const TOKEN = process.env.GITHUB_TOKEN;
if (!TOKEN) { console.error('GITHUB_TOKEN missing'); process.exit(2); }
const msg = process.argv[2] || 'BWRE: sync';
const API = 'https://api.github.com';
const H = { Authorization: 'token ' + TOKEN, 'User-Agent': 'bwre-push', Accept: 'application/vnd.github+json' };

async function api(method, url, body) {
  for (let attempt = 1; attempt <= 4; attempt++) {
    try {
      const res = await fetch(API + url, { method, headers: { ...H, 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
      const txt = await res.text();
      if (res.status >= 500 || res.status === 403) { await new Promise(r => setTimeout(r, 1500 * attempt)); continue; }
      if (!res.ok) throw new Error(method + ' ' + url + ' -> ' + res.status + ' ' + txt.slice(0, 300));
      return txt ? JSON.parse(txt) : {};
    } catch (e) { if (attempt === 4) throw e; await new Promise(r => setTimeout(r, 1500 * attempt)); }
  }
  throw new Error('api retries exhausted');
}

async function ensureInitialized() {
  try { await api('GET', '/repos/' + OWNER + '/' + REPO + '/git/ref/heads/' + BRANCH); return; } catch {}
  console.log('repo empty -> creating initial commit through the contents API');
  const p = 'README.md';
  const buf = fs.readFileSync(path.join(ROOT, p));
  await api('PUT', '/repos/' + OWNER + '/' + REPO + '/contents/' + p, { message: 'init', content: buf.toString('base64') });
}
await ensureInitialized();

const files = execFileSync('git', ['ls-files'], { cwd: ROOT, encoding: 'utf8' }).split('\n').filter(Boolean);
console.log('files: ' + files.length);
const blobs = new Array(files.length);
let next = 0;
async function worker() {
  while (true) {
    const i = next++;
    if (i >= files.length) return;
    const p = files[i];
    const buf = fs.readFileSync(path.join(ROOT, p));
    const r = await api('POST', '/repos/' + OWNER + '/' + REPO + '/git/blobs', { content: buf.toString('base64'), encoding: 'base64' });
    blobs[i] = { path: p, mode: '100644', type: 'blob', sha: r.sha };
    if ((i + 1) % 50 === 0) console.log('  blobs ' + (i + 1) + '/' + files.length);
  }
}
await Promise.all(Array.from({ length: 2 }, worker));
const tree = await api('POST', '/repos/' + OWNER + '/' + REPO + '/git/trees', { tree: blobs });
let parents = [];
try { const ref = await api('GET', '/repos/' + OWNER + '/' + REPO + '/git/ref/heads/' + BRANCH); parents = [ref.object.sha]; } catch {}
const commit = await api('POST', '/repos/' + OWNER + '/' + REPO + '/git/commits', { message: msg, tree: tree.sha, parents });
if (parents.length) await api('PATCH', '/repos/' + OWNER + '/' + REPO + '/git/refs/heads/' + BRANCH, { sha: commit.sha, force: true });
else await api('POST', '/repos/' + OWNER + '/' + REPO + '/git/refs', { ref: 'refs/heads/' + BRANCH, sha: commit.sha });
console.log('pushed ' + commit.sha.slice(0, 10) + ' (' + files.length + ' files)');
