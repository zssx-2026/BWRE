// Write hub/<id>/README.md for every hub directory: artifact list with size + sha256,
// the exact build command and how to use the artifact. Reads code/<id>/entry.json.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const ROOT = 'D:\\dev\\Codehub\\BWRE';
function sha(p) { return crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex').toUpperCase(); }
for (const d of fs.readdirSync(path.join(ROOT, 'hub'), { withFileTypes: true })) {
  if (!d.isDirectory()) continue;
  const hd = path.join(ROOT, 'hub', d.name);
  const arts = fs.readdirSync(hd, { withFileTypes: true }).filter((e) => e.isFile() && e.name !== 'README.md');
  let entry = {};
  const ep = path.join(ROOT, 'code', d.name, 'entry.json');
  if (fs.existsSync(ep)) entry = JSON.parse(fs.readFileSync(ep, 'utf8'));
  const L = [];
  L.push('# hub/' + d.name + ' — BWRE/1 产物');
  L.push('');
  if (arts.length === 0) {
    L.push('（尚无产物）');
  } else {
    L.push('| 产物 | 字节 | sha256(前32) |');
    L.push('| --- | --- | --- |');
    for (const a of arts) {
      const p = path.join(hd, a.name);
      L.push('| ' + a.name + ' | ' + fs.statSync(p).size + ' | ' + sha(p).slice(0, 32) + ' |');
    }
  }
  L.push('');
  L.push('构建命令：' + (entry.build || '见 code/' + d.name + '/README.md'));
  L.push('运行命令：' + (entry.run || '-'));
  L.push('工具链：' + (entry.toolchain || '-'));
  L.push('tier：' + (entry.tier || '-') + '  status：' + (entry.status || '-'));
  L.push('');
  L.push('BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/' + d.name + '/。');
  L.push('');
  fs.writeFileSync(path.join(hd, 'README.md'), L.join('\n'));
  console.log('wrote hub/' + d.name + '/README.md (' + arts.length + ' artifacts)');
}