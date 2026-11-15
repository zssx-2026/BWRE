// Scene + event parsing for BWRE/1 (spec section 2).
import { tokenize, permille, toInt } from './tokenizer.mjs';

export const DEFAULT_THEME = {
  bg: '#1b1b1b', chrome: '#2b2b2b', border: '#0e0e0e', text: '#d6d6d6', accent: '#2d7ff9',
  panel: '#232323', panelHeader: '#2f2f2f', tabActive: '#3a3a3a', tabIdle: '#262626',
  btnHover: '#3f3f3f', radius: '8', titleH: '40', tabH: '32', panelH: '28', statusH: '24',
  splitW: '6', btnW: '46',
};

export function parseScene(text) {
  const sc = {
    id: 'scene', w: 800, h: 600, dpi: 1, state: 'normal', active: 1, title: 'BWRE',
    theme: { ...DEFAULT_THEME }, dock: null, tabs: [], activeTab: 0,
    menu: { open: 0, items: [] }, hits: [],
  };
  const stack = [];
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const t = tokenize(line);
    switch (t[0]) {
      case 'scene':
        sc.id = t[1];
        sc.w = toInt(t[2]);
        sc.h = toInt(t[3]);
        sc.dpi = parseFloat(t[4]);
        sc.state = t[5];
        sc.active = toInt(t[6]);
        sc.title = t[7] === undefined ? 'BWRE' : t[7];
        break;
      case 'theme':
        for (const kv of t.slice(1)) {
          const p = kv.indexOf('=');
          if (p > 0) sc.theme[kv.slice(0, p)] = kv.slice(p + 1);
        }
        break;
      case 'dock': {
        const depth = toInt(t[1]);
        const node = t[2] === 'panel'
          ? { kind: 'panel', name: t[3] }
          : { kind: 'split', axis: t[2], ratio: permille(t[3]), children: [] };
        while (stack.length > depth) stack.pop();
        if (depth === 0) sc.dock = node;
        else {
          const parent = stack[depth - 1];
          if (!parent || parent.kind !== 'split') throw new Error('dock: bad parent depth ' + depth);
          parent.children.push(node);
        }
        stack[depth] = node;
        break;
      }
      case 'tabs': sc.tabs = t.slice(2); break;
      case 'active': sc.activeTab = toInt(t[1]); break;
      case 'menu': sc.menu.open = toInt(t[1]); sc.menu.items = t.slice(3); break;
      case 'hits': sc.hits = []; break;
      case 'hit': sc.hits.push({ x: toInt(t[1]), y: toInt(t[2]) }); break;
      default: break; // unknown scene directives are ignored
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
    titleH: toInt(th.titleH), tabH: toInt(th.tabH), panelH: toInt(th.panelH), statusH: toInt(th.statusH),
    splitW: toInt(th.splitW), btnW: toInt(th.btnW), radius: toInt(th.radius),
  };
}
