// BWRE/1 layout (spec section 4). Integer arithmetic only: a split child gets
// a = floor((avail * permille + 500) / 1000) of the axis, clamped so both
// children keep at least MIN_CHILD px when the axis allows it.
import { metrics } from './scene.mjs';

export const MIN_CHILD = 120;
export const RESIZE = 6;

export const clamp = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);

export function layout(sc, ratios = null) {
  const W = sc.w;
  const H = sc.h;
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

  // Tabs grow with their label but stay between 120 and 220 px, and never
  // cross the right-hand 8 px gutter.
  let tx = 8;
  for (let i = 0; i < sc.tabs.length; i++) {
    const label = sc.tabs[i];
    let tw = clamp(60 + 7 * [...label].length, 120, 220);
    if (tx + tw > W - 8) tw = Math.max(0, W - 8 - tx);
    const ty = m.titleH;
    push('tab.' + i, 'tab', tx, ty, tw, m.tabH);
    push('tabclose.' + i, 'tabclose', tx + tw - 24, ty + Math.floor((m.tabH - 16) / 2), 16, 16);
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
    const sid = String(splits.length + 1);
    const ratio = ratios && ratios.has(sid) ? ratios.get(sid) : node.ratio;
    const lo = Math.min(MIN_CHILD, avail);
    const a = clamp(Math.floor((avail * ratio + 500) / 1000), lo, avail - lo);
    const aRect = horiz ? { x: rect.x, y: rect.y, w: a, h: rect.h } : { x: rect.x, y: rect.y, w: rect.w, h: a };
    const sRect = horiz
      ? { x: rect.x + a, y: rect.y, w: m.splitW, h: rect.h }
      : { x: rect.x, y: rect.y + a, w: rect.w, h: m.splitW };
    const bRect = horiz
      ? { x: rect.x + a + m.splitW, y: rect.y, w: avail - a, h: rect.h }
      : { x: rect.x, y: rect.y + a + m.splitW, w: rect.w, h: avail - a };
    splits.push({ id: sid, axis: node.axis, ratio, rect, sRect, avail });
    walk(node.children[0], aRect);
    push('splitter.' + sid, 'splitter', sRect.x, sRect.y, sRect.w, sRect.h);
    walk(node.children[1], bRect);
  };
  if (sc.dock) walk(sc.dock, { x: 0, y: dy, w: W, h: dh });

  if (sc.menu.open) {
    const mh = 32;
    const mw = 200;
    push('menu', 'menu', 8, m.titleH, mw, mh * sc.menu.items.length);
    for (let i = 0; i < sc.menu.items.length; i++) push('menu.' + i, 'menuitem', 8, m.titleH + i * mh, mw, mh);
  }
  return { rects, splits, metrics: m };
}

export function findRect(L, id) {
  for (const r of L.rects) if (r.id === id) return r;
  return null;
}
