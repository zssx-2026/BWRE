#!/usr/bin/env node
// Merge every code/<id>/entry.json into manifest.json (single writer: the Lead).
import fs from 'node:fs';
import path from 'node:path';
const ROOT = path.resolve(import.meta.dirname, '..', '..');
const manifest = JSON.parse(fs.readFileSync(path.join(ROOT, 'manifest.json'), 'utf8'));
const byId = new Map(manifest.languages.map((l) => [l.id, l]));
for (const d of fs.readdirSync(path.join(ROOT, 'code'), { withFileTypes: true })) {
  if (!d.isDirectory()) continue;
  const ep = path.join(ROOT, 'code', d.name, 'entry.json');
  if (!fs.existsSync(ep)) continue;
  const e = JSON.parse(fs.readFileSync(ep, 'utf8'));
  byId.set(e.id || d.name, { ...(byId.get(e.id || d.name) || {}), ...e });
}
manifest.languages = [...byId.values()].sort((a, b) => a.id.localeCompare(b.id));
fs.writeFileSync(path.join(ROOT, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
console.log('manifest.json: ' + manifest.languages.length + ' languages');
