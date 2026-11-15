#!/usr/bin/env node
// BWRE reference engine — spec BWRE/1
// Deterministic layout, hit-test and interaction state machine for Adobe-style
// self-rendered windows. This file is the normative oracle: every language port
// must reproduce its canonical output byte-for-byte (language line excepted).
import fs from 'node:fs';

export const SPEC = 'BWRE/1';
const MIN_CHILD = 120;
const RESIZE = 6;

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const num = (v) => String(Math.trunc(v));

// Ratios are integer permille (720 = 0.72) so every language can reproduce the
// layout with pure integer arithmetic — no floating point anywhere.
export function permille(s) {
  s = String(s).trim();
  let neg = false;
  if (s.startsWith('-')) { neg = true; s = s.slice(1); }
  const dot = s.indexOf('.');
  let ip = dot < 0 ? s : s.slice(0, dot);
  let fp = dot < 0 ? '' : s.slice(dot + 1);
  ip = ip === '' ? '0' : ip;
  fp = (fp + '000').slice(0, 3);
  const v = parseInt(ip, 10) * 1000 + parseInt(fp, 10);
  return neg ? -v : v;
}

function tokenize(line) {
  const out = [];
  let i = 0;
  while (i < line.length) {
    while (i < line.length && /\s/.test(line[i])) i++;
    if (i >= line.length) break;
    if (line[i] === '"') {
      i++;
      let s = '';
      while (i < line.length && line[i] !== '"') {
        if (line[i] === '\\' && i + 1 < line.length) i++;
        s += line[i++];
      }
      i++;
      out.push(s);
    } else {
      let s = '';
      while (i < line.length && !/\s/.test(line[i])) s += line[i++];
      out.push(s);
    }
  }
  return out;
}

export function parseScene(text) {
  const sc = {
    id: 'scene', w: 800, h: 600, dpi: 1, state: 'normal', active: 1, title: 'BWRE',
    theme: {}, dock: null, tabs: [], activeTab: 0, menu: { open: 0, items: [] }, hits: [],
  };
  const defaultTheme = {
    bg: '#1b1b1b', chrome: '#2b2b2b', border: '#0e0e0e', text: '#d6d6d6', accent: '#2d7ff9',
    panel: '#232323', panelHeader: '#2f2f2f', tabActive: '#3a3a3a', tabIdle: '#262626',
    btnHover: '#3f3f3f', radius: '8', titleH: '40', tabH: '32', panelH: '28', statusH: '24',
    splitW: '6', btnW: '46',
  };
  sc.theme = { ...defaultTheme };
  const stack = [];
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const t = tokenize(line);
    const k = t[0];
    if (k === 'scene') {
      sc.id = t[1]; sc.w = +t[2]; sc.h = +t[3]; sc.dpi = +t[4]; sc.state = t[5]; sc.active = +t[6];
      sc.title = t[7] ?? 'BWRE';
    } else if (k === 'theme') {
      for (const kv of t.slice(1)) {
        const p = kv.indexOf('=');
        if (p > 0) sc.theme[kv.slice(0, p)] = kv.slice(p + 1);
      }
    } else if (k === 'dock') {
      const depth = +t[1];
      const node = t[2] === 'panel' ? { kind: 'panel', name: t[3] } : { kind: 'split', axis: t[2], ratio: permille(t[3]), children: [] };
      while (stack.length > depth) stack.pop();
      if (depth === 0) sc.dock = node;
      else {
        const parent = stack[depth - 1];
        if (!parent || parent.kind !== 'split') throw new Error('dock: bad parent depth ' + depth);
        parent.children.push(node);
      }
      stack[depth] = node;
    } else if (k === 'tabs') {
      sc.tabs = t.slice(2);
    } else if (k === 'active') {
      sc.activeTab = +t[1];
    } else if (k === 'menu') {
      sc.menu.open = +t[1];
      sc.menu.items = t.slice(3);
    } else if (k === 'hits') {
      sc.hits = [];
    } else if (k === 'hit') {
      sc.hits.push({ x: +t[1], y: +t[2] });
    }
  }
  return sc;
}

export function parseEvents(text) {
  const ev = [];
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const t = tokenize(line);
    ev.push({ type: t[0], a: t[1], b: t[2], c: t[3] });
  }
  return ev;
}

export function metrics(sc) {
  const th = sc.theme;
  return {
    titleH: +th.titleH, tabH: +th.tabH, panelH: +th.panelH, statusH: +th.statusH,
    splitW: +th.splitW, btnW: +th.btnW, radius: +th.radius,
  };
}

// layout(sc, ratios?) — ratios optionally overrides split ratios by splitter id.
export function layout(sc, ratios = null) {
  const W = sc.w, H = sc.h;
  const m = metrics(sc);
  const rects = [];
  const splits = [];
  const push = (id, role, x, y, w, h) => rects.push({ id, role, x, y, w, h });

  push('frame', 'frame', 0, 0, W, H);
  push('titlebar', 'titlebar', 0, 0, W, m.titleH);
  const bw = m.btnW;
  push('button.min', 'button', W - 3 * bw, 0, bw, m.titleH);
  push('button.max', 'button', W - 2 * bw, 0, bw, m.titleH);
  push('button.close', 'button', W - bw, 0, bw, m.titleH);
  push('tabstrip', 'tabstrip', 0, m.titleH, W, m.tabH);

  let tx = 8;
  for (let i = 0; i < sc.tabs.length; i++) {
    const label = sc.tabs[i];
    let tw = clamp(60 + 7 * label.length, 120, 220);
    if (tx + tw > W - 8) tw = Math.max(0, W - 8 - tx);
    const ty = m.titleH;
    push('tab.' + i, 'tab', tx, ty, tw, m.tabH);
    const cx = tx + tw - 24;
    const cy = ty + Math.floor((m.tabH - 16) / 2);
    push('tabclose.' + i, 'tabclose', cx, cy, 16, 16);
    tx += tw + 2;
  }

  push('statusbar', 'statusbar', 0, H - m.statusH, W, m.statusH);
  const dy = m.titleH + m.tabH;
  const dh = H - dy - m.statusH;
  push('docarea', 'docarea', 0, dy, W, dh);

  const walk = (node, rect) => {
    if (node.kind === 'panel') {
      push('panel.' + node.name, 'panel', rect.x, rect.y, rect.w, rect.h);
      push('panelheader.' + node.name, 'panelheader', rect.x, rect.y, rect.w, m.panelH);
      return;
    }
    const horiz = node.axis === 'h';
    const avail = (horiz ? rect.w : rect.h) - m.splitW;
    const ratio = ratios && ratios.has(String(splits.length + 1)) ? ratios.get(String(splits.length + 1)) : node.ratio;
    let a = Math.floor((avail * ratio + 500) / 1000);
    a = clamp(a, Math.min(MIN_CHILD, avail), avail - Math.min(MIN_CHILD, avail));
    const aRect = horiz ? { x: rect.x, y: rect.y, w: a, h: rect.h } : { x: rect.x, y: rect.y, w: rect.w, h: a };
    const sRect = horiz ? { x: rect.x + a, y: rect.y, w: m.splitW, h: rect.h } : { x: rect.x, y: rect.y + a, w: rect.w, h: m.splitW };
    const bRect = horiz ? { x: rect.x + a + m.splitW, y: rect.y, w: avail - a, h: rect.h } : { x: rect.x, y: rect.y + a + m.splitW, w: rect.w, h: avail - a };
    const sid = String(splits.length + 1);
    splits.push({ id: sid, axis: node.axis, ratio, rect, sRect, avail });
    walk(node.children[0], aRect);
    push('splitter.' + sid, 'splitter', sRect.x, sRect.y, sRect.w, sRect.h);
    walk(node.children[1], bRect);
  };
  if (sc.dock) walk(sc.dock, { x: 0, y: dy, w: W, h: dh });

  if (sc.menu.open) {
    const mh = 32, mw = 200;
    push('menu', 'menu', 8, m.titleH, mw, mh * sc.menu.items.length);
    for (let i = 0; i < sc.menu.items.length; i++) push('menu.' + i, 'menuitem', 8, m.titleH + i * mh, mw, mh);
  }
  return { rects, splits, metrics: m };
}

const inside = (r, x, y) => x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h;

// hitTest(sc, L, x, y, ctx?) — ctx = {state, menu}
export function hitTest(sc, L, x, y, ctx = null) {
  const state = ctx && ctx.state ? ctx.state : sc.state;
  const menuOpen = ctx && ctx.menu !== undefined ? ctx.menu : sc.menu.open;
  const find = (id) => L.rects.find((r) => r.id === id);
  if (menuOpen) {
    const menu = find('menu');
    if (menu && inside(menu, x, y)) {
      for (let i = 0; i < sc.menu.items.length; i++) {
        const it = find('menu.' + i);
        if (it && inside(it, x, y)) return 'menu.' + i;
      }
      return 'menu';
    }
  }
  if (state === 'normal') {
    const e = RESIZE;
    if (x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
      const l = x < e, r = x >= sc.w - e, t = y < e, b = y >= sc.h - e;
      if (t && l) return 'resize.nw';
      if (t && r) return 'resize.ne';
      if (b && l) return 'resize.sw';
      if (b && r) return 'resize.se';
      if (t) return 'resize.n';
      if (b) return 'resize.s';
      if (l) return 'resize.w';
      if (r) return 'resize.e';
    }
  }
  for (const id of ['button.close', 'button.max', 'button.min']) {
    const r = find(id);
    if (r && inside(r, x, y)) return id;
  }
  for (let i = 0; i < sc.tabs.length; i++) {
    const c = find('tabclose.' + i);
    if (c && inside(c, x, y)) return 'tabclose.' + i;
    const t = find('tab.' + i);
    if (t && inside(t, x, y)) return 'tab.' + i;
  }
  for (const s of L.splits) if (inside(s.sRect, x, y)) return 'splitter.' + s.id;
  for (const r of L.rects) {
    if (r.role === 'panelheader' && inside(r, x, y)) return 'panelheader.' + r.id.slice(12);
  }
  const ts = find('tabstrip');
  if (ts && inside(ts, x, y)) return 'tabstrip';
  const tb = find('titlebar');
  if (tb && inside(tb, x, y)) return 'caption';
  const sb = find('statusbar');
  if (sb && inside(sb, x, y)) return 'statusbar';
  if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return 'client';
  return 'outside';
}

export function run(sc, events) {
  const m = metrics(sc);
  const L0 = layout(sc);
  const hits = sc.hits.map((h) => ({ x: h.x, y: h.y, token: hitTest(sc, L0, h.x, h.y, { state: sc.state, menu: sc.menu.open }) }));

  const st = { active: sc.active, state: sc.state, activeTab: sc.activeTab, menu: sc.menu.open };
  const ratios = new Map(L0.splits.map((s) => [s.id, s.ratio]));
  const ops = [];
  let drag = null;
  let hover = null;
  const W = sc.w;

  for (const e of events) {
    const x = +e.a, y = +e.b;
    if (e.type === 'down') {
      let tok = hitTest(sc, layout(sc, ratios), x, y, { state: st.state, menu: st.menu });
      if (!st.active) { st.active = 1; ops.push('activate'); }
      if (st.menu && !tok.startsWith('menu')) {
        st.menu = 0;
        ops.push('menu.close');
        tok = hitTest(sc, layout(sc, ratios), x, y, { state: st.state, menu: st.menu });
      }
      if (tok === 'caption' || tok === 'tabstrip') { drag = { mode: 'move', lastX: x, lastY: y, snapped: false }; ops.push('drag.start move'); }
      else if (tok.startsWith('resize.')) { drag = { mode: 'resize', edge: tok.slice(7), lastX: x, lastY: y }; ops.push('resize.start ' + drag.edge); }
      else if (tok === 'button.min') { st.state = 'minimized'; ops.push('minimize'); }
      else if (tok === 'button.max') {
        if (st.state === 'maximized') { st.state = 'normal'; ops.push('restore'); } else { st.state = 'maximized'; ops.push('maximize'); }
      } else if (tok === 'button.close') { ops.push('close'); }
      else if (tok.startsWith('tabclose.')) {
        const i = +tok.slice(9);
        ops.push('close-tab ' + i);
        sc = { ...sc, tabs: sc.tabs.filter((_, k) => k !== i) };
        st.activeTab = clamp(st.activeTab, 0, Math.max(0, sc.tabs.length - 1));
        if (sc.tabs.length === 0) ops.push('close');
      } else if (tok.startsWith('tab.')) { st.activeTab = +tok.slice(4); ops.push('activate-tab ' + st.activeTab); }
      else if (tok.startsWith('splitter.')) { const sid = tok.slice(9); drag = { mode: 'splitter', sid, lastX: x, lastY: y }; ops.push('splitter.start ' + sid); }
      else if (tok.startsWith('panelheader.')) { ops.push('panel.drag ' + tok.slice(12)); }
      else if (tok.startsWith('menu.')) { ops.push('menu.command ' + tok.slice(5)); st.menu = 0; }
    } else if (e.type === 'move') {
      if (drag && drag.mode === 'move') {
        const dx = x - drag.lastX, dy = y - drag.lastY;
        drag.lastX = x; drag.lastY = y;
        ops.push('window.move ' + dx + ' ' + dy);
        if (!drag.snapped) {
          if (y <= 6) { ops.push('snap.top'); drag.snapped = true; }
          else if (x <= 6) { ops.push('snap.left'); drag.snapped = true; }
          else if (x >= W - 6) { ops.push('snap.right'); drag.snapped = true; }
        }
      } else if (drag && drag.mode === 'resize') {
        const dx = x - drag.lastX, dy = y - drag.lastY;
        drag.lastX = x; drag.lastY = y;
        ops.push('resize ' + drag.edge + ' ' + dx + ' ' + dy);
      } else if (drag && drag.mode === 'splitter') {
        const Lc = layout(sc, ratios);
        const sp = Lc.splits.find((s) => s.id === drag.sid);
        if (sp) {
          const pos = sp.axis === 'h' ? x - sp.rect.x : y - sp.rect.y;
          const ratio = clamp(Math.floor((1000 * pos + Math.floor(sp.avail / 2)) / sp.avail), 200, 800);
          ratios.set(drag.sid, ratio);
          ops.push('splitter ' + drag.sid + ' ' + ratio);
        }
      } else {
        const tok = hitTest(sc, layout(sc, ratios), x, y, { state: st.state, menu: st.menu });
        if (tok !== hover) { hover = tok; ops.push('hover ' + tok); }
      }
    } else if (e.type === 'up') {
      if (drag) { ops.push((drag.mode === 'move' ? 'drag' : drag.mode) + '.end'); drag = null; }
    } else if (e.type === 'dbl') {
      const tok = hitTest(sc, layout(sc, ratios), x, y, { state: st.state, menu: st.menu });
      if (tok === 'caption' || tok === 'tabstrip') {
        if (st.state === 'maximized') { st.state = 'normal'; ops.push('restore'); } else { st.state = 'maximized'; ops.push('maximize'); }
      }
    } else if (e.type === 'key') {
      if (e.a === 'Escape' && st.menu) { st.menu = 0; ops.push('menu.close'); }
      else if (e.a === 'F11') {
        if (st.state === 'maximized') { st.state = 'normal'; ops.push('restore'); } else { st.state = 'maximized'; ops.push('maximize'); }
      }
    }
  }

  const L = layout(sc, ratios);
  const lines = [];
  for (const r of L.rects) lines.push(['L', r.id, r.role, num(r.x), num(r.y), num(r.w), num(r.h)].join(' '));
  for (const h of hits) lines.push(['H', num(h.x), num(h.y), h.token].join(' '));
  for (const o of ops) lines.push('O ' + o);
  const rat = L.splits.map((s) => s.id + ':' + ratios.get(s.id)).join(';') || '-';
  lines.push('S active=' + (st.active ? 1 : 0) + ' state=' + st.state + ' tab=' + st.activeTab + ' menu=' + st.menu + ' ratios=' + rat);
  return { lines, state: st, ratios, ops, hits, layout: L };
}

export function canonical(sc, events, lang = 'reference') {
  const res = run(sc, events);
  return [SPEC + ' ' + lang, ...res.lines, 'END'].join('\n') + '\n';
}

export function main(argv) {
  let scenePath = null, eventsPath = null, lang = 'reference';
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--scene') scenePath = argv[++i];
    else if (argv[i] === '--events') eventsPath = argv[++i];
    else if (argv[i] === '--lang') lang = argv[++i];
  }
  const sc = parseScene(fs.readFileSync(scenePath, 'utf8'));
  const ev = eventsPath ? parseEvents(fs.readFileSync(eventsPath, 'utf8')) : [];
  process.stdout.write(canonical(sc, ev, lang));
}

import { pathToFileURL } from 'node:url';
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) main(process.argv.slice(2));
