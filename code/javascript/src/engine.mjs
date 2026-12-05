// BWRE/1 event loop for the JavaScript port (spec section 6).
// Mirrors spec/reference/engine.mjs exactly: integer permille layout, hit-test
// priority, drag/resize/splitter state machine, snap latch.
import { parseScene, parseEvents, metrics } from './scene.mjs';
import { layout, clamp, MIN_CHILD } from './layout.mjs';
import { hitTest } from './hit.mjs';

export const SPEC = 'BWRE/1';
const num = (v) => String(Math.trunc(v));

export function run(sc, events) {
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
  return { lines, state: st, ratios, layoutOut: L, hits, ops };
}

export function canonical(sc, events, lang = 'javascript') {
  const res = run(sc, events);
  return [SPEC + ' ' + lang, ...res.lines, 'END'].join('\n') + '\n';
}

export { parseScene, parseEvents };