// BWRE/1 hit-test (spec section 5): first matching token wins, half-open rects.
import { RESIZE } from './layout.mjs';
import { findRect } from './layout.mjs';

export const inside = (r, x, y) => x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h;

export function hitTest(sc, L, x, y, ctx = null) {
  const state = ctx && ctx.state ? ctx.state : sc.state;
  const menuOpen = ctx && ctx.menu !== undefined ? ctx.menu : sc.menu.open;
  const find = (id) => findRect(L, id);

  // 1. the menu overlay owns every point it covers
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
  // 2. the 6 px resize frame wins over every child while the window is normal
  if (state === 'normal' && x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
    const e = RESIZE;
    const l = x < e;
    const r = x >= sc.w - e;
    const t = y < e;
    const b = y >= sc.h - e;
    if (t && l) return 'resize.nw';
    if (t && r) return 'resize.ne';
    if (b && l) return 'resize.sw';
    if (b && r) return 'resize.se';
    if (t) return 'resize.n';
    if (b) return 'resize.s';
    if (l) return 'resize.w';
    if (r) return 'resize.e';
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
  for (const r of L.rects) if (r.role === 'panelheader' && inside(r, x, y)) return 'panelheader.' + r.id.slice(12);
  const ts = find('tabstrip');
  if (ts && inside(ts, x, y)) return 'tabstrip';
  const tb = find('titlebar');
  if (tb && inside(tb, x, y)) return 'caption';
  const sb = find('statusbar');
  if (sb && inside(sb, x, y)) return 'statusbar';
  if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return 'client';
  return 'outside';
}
