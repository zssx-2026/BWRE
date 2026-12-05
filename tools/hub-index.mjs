#!/usr/bin/env node
// Build hub/README.md: one row per published library artifact with size + sha256.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
const ROOT = path.resolve(import.meta.dirname, '..', '..');
const hub = path.join(ROOT, 'hub');
const rows = [];
for (const dir of fs.readdirSync(hub, { withFileTypes: true })) {
  if (!dir.isDirectory()) continue;
  const p = path.join(hub, dir.name);
  for (const f of fs.readdirSync(p, { withFileTypes: true })) {
    if (!f.isFile() || f.name === 'README.md') continue;
    const full = path.join(p, f.name);
    const buf = fs.readFileSync(full);
    rows.push({ lang: dir.name, file: dir.name + '/' + f.name, size: buf.length, sha: crypto.createHash('sha256').update(buf).digest('hex') });
  }
}
rows.sort((a, b) => a.lang.localeCompare(b.lang) || a.file.localeCompare(b.file));
const md = ['# hub — 已发布的库产物', '',
  '每种语言一个目录：编译产物（静态库/动态库/jar/dll/wheel/npm 包/rlib/…）或可复用的源码包，',
  '附构建命令与用法。下表由 tools/hub-index.mjs 自动生成（size 为字节，sha256 为文件摘要）。', '',
  '| language | artifact | size (B) | sha256 |', '|---|---|---|---|',
  ...rows.map((r) => '| ' + r.lang + ' | ' + r.file + ' | ' + r.size + ' | ' + r.sha.slice(0, 16) + '… |'), '',
  '共 ' + rows.length + ' 个产物，覆盖 ' + new Set(rows.map((r) => r.lang)).size + ' 种语言。'].join('\n') + '\n';
fs.writeFileSync(path.join(hub, 'README.md'), md);
console.log('hub index: ' + rows.length + ' artifacts / ' + new Set(rows.map((r) => r.lang)).size + ' languages');
