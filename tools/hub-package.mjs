// Build source-package hub artifacts (tar.gz) for interpreted languages already 9/9,
// and write a hub README with artifact name, size and sha256.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const ROOT = 'D:\\dev\\Codehub\\BWRE';
const EXT = new Set(['.py', '.pl', '.pm', '.rb', '.php', '.mjs', '.js', '.ts', '.lua', '.tcl', '.sh', '.R', '.hs', '.ml', '.mli', '.erl', '.hrl', '.zig', '.dart', '.scala', '.java', '.kt', '.c', '.cpp', '.cs', '.go', '.rs', '.pas', '.adb', '.ads', '.f90', '.f', '.cbl', '.cob', '.sol', '.v', '.sv', '.awk', '.sas', '.lisp', '.cl', '.scm', '.prolog', '.plsql', '.sql']);
function walk(d) {
  const out = [];
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name);
    if (e.isDirectory()) out.push(...walk(p));
    else if (EXT.has(path.extname(e.name))) out.push(p);
  }
  return out.sort();
}
function sha(p) { return crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex').toUpperCase(); }
for (const id of process.argv.slice(2)) {
  const srcDir = path.join(ROOT, 'code', id);
  if (!fs.existsSync(srcDir)) { console.log('NO_SRC ' + id); continue; }
  const files = walk(srcDir);
  if (!files.length) { console.log('NO_FILES ' + id); continue; }
  const hubDir = path.join(ROOT, 'hub', id);
  fs.mkdirSync(hubDir, { recursive: true });
  const stage = path.join(fs.mkdtempSync(path.join(process.env.TEMP || 'C:\\Windows\\Temp', 'bwre-')), id);
  for (const f of files) {
    const rel = path.relative(srcDir, f);
    const dst = path.join(stage, rel);
    fs.mkdirSync(path.dirname(dst), { recursive: true });
    fs.copyFileSync(f, dst);
  }
  const art = 'bwre-' + id + '-1.0.0.tar.gz';
  const artPath = path.join(hubDir, art);
  fs.rmSync(artPath, { force: true });
  const r = spawnSync('C:\\Windows\\System32\\tar.exe', ['-czf', artPath, '-C', stage, '.'], { encoding: 'utf8' });
  if (r.status !== 0) { console.log('FAIL ' + id + ' ' + (r.stderr || r.stdout)); continue; }
  console.log([id, art, fs.statSync(artPath).size, sha(artPath).slice(0, 16), files.length + ' files'].join(' | '));
}