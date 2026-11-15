#!/usr/bin/env node
// Render a BWRE scene to SVG using the reference engine's layout.
import fs from 'node:fs';
import path from 'node:path';
import { parseScene, parseEvents, run } from '../../spec/reference/engine.mjs';

const arg = (n, d) => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : d; };
const ROOT = path.resolve(import.meta.dirname, '..', '..');
const scenePath = arg('scene', 'spec/scenes/editor.scene');
const eventsPath = arg('events', null);
const outPath = arg('out', 'docs/screenshots/out.svg');
const sc = parseScene(fs.readFileSync(path.resolve(ROOT, scenePath), 'utf8'));
const ev = eventsPath ? parseEvents(fs.readFileSync(path.resolve(ROOT, eventsPath), 'utf8')) : [];
const res = run(sc, ev);
const th = sc.theme;
const W = sc.w, H = sc.h;
const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const rect = (r, fill, extra = '') => '<rect x="' + r.x + '" y="' + r.y + '" width="' + r.w + '" height="' + r.h + '" fill="' + fill + '" ' + extra + '/>';
const text = (x, y, s, size, fill, anchor = 'start', weight = '400') =>
  '<text x="' + x + '" y="' + y + '" font-family="Segoe UI, Inter, sans-serif" font-size="' + size + '" font-weight="' + weight + '" fill="' + fill + '" text-anchor="' + anchor + '">' + esc(s) + '</text>';

const byId = new Map(res.layout.rects.map((r) => [r.id, r]));
const out = [];
out.push('<svg xmlns="http://www.w3.org/2000/svg" width="' + W + '" height="' + H + '" viewBox="0 0 ' + W + ' ' + H + '">');
out.push('<rect width="' + W + '" height="' + H + '" fill="' + th.bg + '"/>');
out.push(rect(byId.get('frame'), th.bg));
out.push(rect(byId.get('titlebar'), th.chrome));
out.push(rect(byId.get('tabstrip'), th.chrome));
for (const r of res.layout.rects) {
  if (r.role === 'tab') {
    const i = +r.id.slice(4);
    out.push(rect(r, i === res.state.activeTab ? th.tabActive : th.tabIdle));
    if (i === res.state.activeTab) out.push('<rect x="' + r.x + '" y="' + r.y + '" width="' + r.w + '" height="2" fill="' + th.accent + '"/>');
    out.push(text(r.x + 14, r.y + Math.round(r.h / 2) + 5, sc.tabs[i] || '', 13, th.text));
  }
  if (r.role === 'tabclose') {
    out.push(text(r.x + 4, r.y + 12, '×', 13, '#8a8a8a'));
  }
  if (r.role === 'panel') out.push(rect(r, th.panel));
  if (r.role === 'panelheader') {
    out.push(rect(r, th.panelHeader));
    out.push(text(r.x + 10, r.y + Math.round(r.h / 2) + 5, r.id.slice(12), 12, th.text, 'start', '600'));
  }
  if (r.role === 'splitter') out.push(rect(r, th.border));
  if (r.role === 'statusbar') {
    out.push(rect(r, th.chrome));
    out.push(text(10, r.y + Math.round(r.h / 2) + 4, 'BWRE/1  ' + W + ' × ' + H + '   zoom 100%   ' + (res.state.state), 11, '#9a9a9a'));
  }
  if (r.role === 'menuitem') {
    const i = +r.id.slice(5);
    out.push(rect(r, th.panelHeader));
    out.push(text(r.x + 12, r.y + Math.round(r.h / 2) + 5, sc.menu.items[i] || '', 13, th.text));
  }
  if (r.role === 'menu') out.push(rect(r, th.panelHeader, 'stroke="' + th.border + '" stroke-width="1"'));
}
// window buttons: glyphs
const btn = (id, kind) => {
  const r = byId.get(id);
  if (!r) return;
  const cx = r.x + r.w / 2, cy = r.y + r.h / 2;
  if (kind === 'min') out.push('<line x1="' + (cx - 6) + '" y1="' + cy + '" x2="' + (cx + 6) + '" y2="' + cy + '" stroke="#c8c8c8" stroke-width="1.5"/>');
  if (kind === 'max') out.push('<rect x="' + (cx - 5) + '" y="' + (cy - 5) + '" width="10" height="10" fill="none" stroke="#c8c8c8" stroke-width="1.5"/>');
  if (kind === 'close') {
    out.push('<line x1="' + (cx - 5) + '" y1="' + (cy - 5) + '" x2="' + (cx + 5) + '" y2="' + (cy + 5) + '" stroke="#c8c8c8" stroke-width="1.5"/>');
    out.push('<line x1="' + (cx + 5) + '" y1="' + (cy - 5) + '" x2="' + (cx - 5) + '" y2="' + (cy + 5) + '" stroke="#c8c8c8" stroke-width="1.5"/>');
  }
};
btn('button.min', 'min'); btn('button.max', 'max'); btn('button.close', 'close');
// title text, right aligned before buttons
const tb = byId.get('titlebar');
const minBtn = byId.get('button.min');
out.push(text(tb.w - minBtn.x - 16, 25, sc.title, 13, '#c8c8c8', 'end'));
out.push('<rect width="' + W + '" height="' + H + '" fill="none" stroke="' + th.border + '" stroke-width="1"/>');
out.push('</svg>');
fs.mkdirSync(path.dirname(path.resolve(ROOT, outPath)), { recursive: true });
fs.writeFileSync(path.resolve(ROOT, outPath), out.join('\n') + '\n');
console.log('wrote ' + outPath + ' (' + out.join('\n').length + ' bytes)');
