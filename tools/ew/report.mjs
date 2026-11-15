#!/usr/bin/env node
// EasyWork status reporter for BWRE. Scans the repo, then pushes the SAME numbers.
// usage: node tools/ew/report.mjs --progress 20 --task "..." --summary "..." [--status working]
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const cfg = JSON.parse(fs.readFileSync(path.join(ROOT, '.ew', 'workspace.json'), 'utf8'));
const arg = (n, d) => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : d; };

const SKIP = new Set(['.git', 'node_modules', '.ew']);
const stats = { fileCount: 0, codeLines: 0, codeChars: 0, sizeBytes: 0, byExt: {} };
function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (SKIP.has(e.name)) continue;
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p);
    else if (e.isFile()) {
      const st = fs.statSync(p);
      stats.fileCount++; stats.sizeBytes += st.size;
      const ext = path.extname(e.name).toLowerCase() || '(none)';
      stats.byExt[ext] = (stats.byExt[ext] || 0) + 1;
      if (st.size < 2_000_000) {
        let text = '';
        try { text = fs.readFileSync(p, 'utf8'); } catch { continue; }
        if (text.includes('\u0000')) continue;
        const lines = text.split('\n');
        stats.codeLines += lines.length;
        stats.codeChars += text.length;
      }
    }
  }
}
walk(ROOT);

const extra = process.argv.includes('--payload') ? JSON.parse(fs.readFileSync(process.argv[process.argv.indexOf('--payload') + 1], 'utf8')) : {};
const payload = {
  id: cfg.id,
  status: extra.status || arg('status', 'working'),
  progress: extra.progress !== undefined ? extra.progress : Number(arg('progress', 0)),
  task: extra.task || arg('task', ''),
  summary: extra.summary || arg('summary', ''),
  scanTargets: ['code', 'spec', 'tools', 'hub', 'README.md', 'manifest.json'],
  goals: extra.goals || [],
  actions: extra.actions || [],
  self_audit: extra.self_audit || { on_track: true, confidence: 70, reflection: '', correction: '' },
  fields: {
    codeChars: stats.codeChars,
    codeLines: stats.codeLines,
    fileCount: stats.fileCount,
    sizeBytes: stats.sizeBytes,
    tokenUsage: Number(arg('tokens', 0)),
    errors: 0,
  },
};

const body = JSON.stringify(payload);
const req = http.request({ host: '127.0.0.1', port: 63107, path: '/input', method: 'POST',
  headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body), Authorization: 'Bearer ' + cfg.token } },
  (res) => { let s = ''; res.on('data', (d) => (s += d)); res.on('end', () => { console.log('HTTP ' + res.statusCode + ' ' + s); console.log('scanned: files=' + stats.fileCount + ' lines=' + stats.codeLines + ' chars=' + stats.codeChars + ' bytes=' + stats.sizeBytes); }); });
req.on('error', (e) => { console.error('ERR ' + e.message); process.exit(1); });
req.write(body); req.end();
