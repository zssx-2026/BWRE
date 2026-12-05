/// BWRE/1 engine: deterministic integer layout, hit-testing and the
/// interaction state machine for Adobe-style self-rendered windows.
///
/// All ratios are integer permille (0.72 -> 720); no floating point is used.
library bwre;

const String specVersion = 'BWRE/1';
const int minChild = 120;
const int resizeEdge = 6;

/// One emitted layout rectangle.
class Rect {
  final String id;
  final String role;
  final int x;
  final int y;
  final int w;
  final int h;
  const Rect(this.id, this.role, this.x, this.y, this.w, this.h);
}

/// One split node recorded while laying out (id = emission order).
class Split {
  final String id;
  final String axis;
  final int ratio;
  final Rect rect;
  final Rect srect;
  final int avail;
  const Split(this.id, this.axis, this.ratio, this.rect, this.srect, this.avail);
}

/// Numeric theme tokens used by layout.
class Metrics {
  final int titleH;
  final int tabH;
  final int panelH;
  final int statusH;
  final int splitW;
  final int btnW;
  final int radius;
  const Metrics(this.titleH, this.tabH, this.panelH, this.statusH, this.splitW, this.btnW, this.radius);
}

/// One node of the dock tree; children are indices into Scene.dockNodes.
class DockNode {
  final String kind;
  final String name;
  final String axis;
  final int ratio;
  final List<int> children = <int>[];
  DockNode(this.kind, this.name, this.axis, this.ratio);
}

/// A parsed .scene file.
class Scene {
  String id = 'scene';
  int w = 800;
  int h = 600;
  int dpi = 1;
  String state = 'normal';
  int active = 1;
  String title = 'BWRE';
  final Map<String, String> theme = defaultTheme();
  int? dock;
  final List<DockNode> dockNodes = <DockNode>[];
  List<String> tabs = <String>[];
  int activeTab = 0;
  int menuOpen = 0;
  List<String> menuItems = <String>[];
  final List<List<int>> hits = <List<int>>[];

  Scene clone() {
    final s = Scene();
    s.id = id;
    s.w = w;
    s.h = h;
    s.dpi = dpi;
    s.state = state;
    s.active = active;
    s.title = title;
    s.theme.addAll(theme);
    s.dock = dock;
    for (final n in dockNodes) {
      final c = DockNode(n.kind, n.name, n.axis, n.ratio);
      c.children.addAll(n.children);
      s.dockNodes.add(c);
    }
    s.tabs = List<String>.from(tabs);
    s.activeTab = activeTab;
    s.menuOpen = menuOpen;
    s.menuItems = List<String>.from(menuItems);
    for (final h in hits) {
      s.hits.add(<int>[h[0], h[1]]);
    }
    return s;
  }
}

/// One parsed .events line.
class Ev {
  final String type;
  final String a;
  final String b;
  final String c;
  const Ev(this.type, this.a, this.b, this.c);
}

/// Result of laying a scene out.
class LayoutResult {
  final List<Rect> rects = <Rect>[];
  final List<Split> splits = <Split>[];
  final Metrics m;
  LayoutResult(this.m);
}

Map<String, String> defaultTheme() {
  return <String, String>{
    'bg': '#1b1b1b',
    'chrome': '#2b2b2b',
    'border': '#0e0e0e',
    'text': '#d6d6d6',
    'accent': '#2d7ff9',
    'panel': '#232323',
    'panelHeader': '#2f2f2f',
    'tabActive': '#3a3a3a',
    'tabIdle': '#262626',
    'btnHover': '#3f3f3f',
    'radius': '8',
    'titleH': '40',
    'tabH': '32',
    'panelH': '28',
    'statusH': '24',
    'splitW': '6',
    'btnW': '46',
  };
}

bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0d || c == 0x0a || c == 0x0b || c == 0x0c;

/// Splits one line into tokens; a double-quoted token may contain spaces and
/// uses backslash to escape the next character.
List<String> tokenize(String line) {
  final units = line.codeUnits;
  final out = <String>[];
  var i = 0;
  final n = units.length;
  while (i < n) {
    while (i < n && _isSpace(units[i])) {
      i++;
    }
    if (i >= n) break;
    if (units[i] == 0x22) {
      i++;
      final buf = StringBuffer();
      while (i < n && units[i] != 0x22) {
        if (units[i] == 0x5c && i + 1 < n) i++;
        buf.writeCharCode(units[i]);
        i++;
      }
      i++;
      out.add(buf.toString());
    } else {
      final buf = StringBuffer();
      while (i < n && !_isSpace(units[i])) {
        buf.writeCharCode(units[i]);
        i++;
      }
      out.add(buf.toString());
    }
  }
  return out;
}

/// Parses a decimal ratio string into integer permille without floats.
int permille(String s) {
  var t = s.trim();
  var neg = false;
  if (t.startsWith('-')) {
    neg = true;
    t = t.substring(1);
  }
  final dot = t.indexOf('.');
  var ip = dot < 0 ? t : t.substring(0, dot);
  var fp = dot < 0 ? '' : t.substring(dot + 1);
  if (ip.isEmpty) ip = '0';
  while (fp.length < 3) {
    fp = fp + '0';
  }
  fp = fp.substring(0, 3);
  final v = int.parse(ip) * 1000 + int.parse(fp);
  return neg ? -v : v;
}

int atoi(String s) => int.tryParse(s.trim()) ?? 0;

String at(List<String> t, int i) => i < t.length ? t[i] : '';

/// Parses the .scene grammar.
Scene parseScene(String text) {
  final sc = Scene();
  final stack = <int>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final t = tokenize(line);
    if (t.isEmpty) continue;
    switch (t[0]) {
      case 'scene':
        if (t.length > 1) sc.id = t[1];
        if (t.length > 2) sc.w = atoi(t[2]);
        if (t.length > 3) sc.h = atoi(t[3]);
        if (t.length > 4) sc.dpi = atoi(t[4]);
        if (t.length > 5) sc.state = t[5];
        if (t.length > 6) sc.active = atoi(t[6]);
        if (t.length > 7) sc.title = t[7];
        break;
      case 'theme':
        for (final kv in t.sublist(1)) {
          final p = kv.indexOf('=');
          if (p > 0) sc.theme[kv.substring(0, p)] = kv.substring(p + 1);
        }
        break;
      case 'dock':
        final depth = atoi(at(t, 1));
        final DockNode node;
        if (at(t, 2) == 'panel') {
          node = DockNode('panel', at(t, 3), '', 0);
        } else {
          node = DockNode('split', '', at(t, 2), permille(at(t, 3)));
        }
        if (depth < 0) throw StateError('dock: bad depth');
        final idx = sc.dockNodes.length;
        sc.dockNodes.add(node);
        if (depth == 0) {
          sc.dock = idx;
        } else {
          if (depth > stack.length) throw StateError('dock: bad parent depth $depth');
          final pi = stack[depth - 1];
          if (sc.dockNodes[pi].kind != 'split') throw StateError('dock: bad parent depth $depth');
          sc.dockNodes[pi].children.add(idx);
        }
        if (depth < stack.length) stack.length = depth;
        stack.add(idx);
        break;
      case 'tabs':
        sc.tabs = t.length > 2 ? t.sublist(2) : <String>[];
        break;
      case 'active':
        sc.activeTab = atoi(at(t, 1));
        break;
      case 'menu':
        sc.menuOpen = atoi(at(t, 1));
        sc.menuItems = t.length > 3 ? t.sublist(3) : <String>[];
        break;
      case 'hits':
        sc.hits.clear();
        break;
      case 'hit':
        sc.hits.add(<int>[atoi(at(t, 1)), atoi(at(t, 2))]);
        break;
    }
  }
  return sc;
}

/// Parses the .events grammar.
List<Ev> parseEvents(String text) {
  final out = <Ev>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final t = tokenize(line);
    if (t.isEmpty) continue;
    out.add(Ev(t[0], at(t, 1), at(t, 2), at(t, 3)));
  }
  return out;
}

/// Extracts the numeric theme tokens.
Metrics metricsOf(Scene sc) {
  int get(String k, int def) => int.tryParse((sc.theme[k] ?? '').trim()) ?? def;
  return Metrics(
    get('titleH', 40),
    get('tabH', 32),
    get('panelH', 28),
    get('statusH', 24),
    get('splitW', 6),
    get('btnW', 46),
    get('radius', 8),
  );
}

int clampInt(int v, int a, int b) => v < a ? a : (v > b ? b : v);

/// Integer floor division (Dart truncates toward zero with ~/).
int floorDiv(int a, int b) {
  final q = a ~/ b;
  if (a % b != 0 && (a < 0) != (b < 0)) return q - 1;
  return q;
}

void _push(LayoutResult out, String id, String role, int x, int y, int w, int h) {
  out.rects.add(Rect(id, role, x, y, w, h));
}

/// Emits the rectangles of section 4 in normative order.
LayoutResult layoutScene(Scene sc, [Map<String, int>? ratios]) {
  final m = metricsOf(sc);
  final out = LayoutResult(m);
  final w = sc.w;
  final h = sc.h;
  _push(out, 'frame', 'frame', 0, 0, w, h);
  _push(out, 'titlebar', 'titlebar', 0, 0, w, m.titleH);
  final bw = m.btnW;
  _push(out, 'button.min', 'button', w - 3 * bw, 0, bw, m.titleH);
  _push(out, 'button.max', 'button', w - 2 * bw, 0, bw, m.titleH);
  _push(out, 'button.close', 'button', w - bw, 0, bw, m.titleH);
  _push(out, 'tabstrip', 'tabstrip', 0, m.titleH, w, m.tabH);

  var tx = 8;
  for (var i = 0; i < sc.tabs.length; i++) {
    final label = sc.tabs[i];
    var tw = clampInt(60 + 7 * label.length, 120, 220);
    if (tx + tw > w - 8) {
      tw = w - 8 - tx;
      if (tw < 0) tw = 0;
    }
    final ty = m.titleH;
    _push(out, 'tab.$i', 'tab', tx, ty, tw, m.tabH);
    _push(out, 'tabclose.$i', 'tabclose', tx + tw - 24, ty + floorDiv(m.tabH - 16, 2), 16, 16);
    tx += tw + 2;
  }

  _push(out, 'statusbar', 'statusbar', 0, h - m.statusH, w, m.statusH);
  final dy = m.titleH + m.tabH;
  final dh = h - dy - m.statusH;
  _push(out, 'docarea', 'docarea', 0, dy, w, dh);

  final root = sc.dock;
  if (root != null) {
    _walk(sc, m, root, 0, dy, w, dh, ratios, out);
  }

  if (sc.menuOpen != 0) {
    const mh = 32;
    const mw = 200;
    _push(out, 'menu', 'menu', 8, m.titleH, mw, mh * sc.menuItems.length);
    for (var i = 0; i < sc.menuItems.length; i++) {
      _push(out, 'menu.$i', 'menuitem', 8, m.titleH + i * mh, mw, mh);
    }
  }
  return out;
}

void _walk(Scene sc, Metrics m, int idx, int rx, int ry, int rw, int rh,
    Map<String, int>? ratios, LayoutResult out) {
  final node = sc.dockNodes[idx];
  if (node.kind == 'panel') {
    _push(out, 'panel.${node.name}', 'panel', rx, ry, rw, rh);
    _push(out, 'panelheader.${node.name}', 'panelheader', rx, ry, rw, m.panelH);
    return;
  }
  final horiz = node.axis == 'h';
  final size = horiz ? rw : rh;
  final avail = size - m.splitW;
  var ratio = node.ratio;
  if (ratios != null) {
    final v = ratios[(out.splits.length + 1).toString()];
    if (v != null) ratio = v;
  }
  final lo = minChild < avail ? minChild : avail;
  var a = floorDiv(avail * ratio + 500, 1000);
  a = clampInt(a, lo, avail - lo);
  final sid = (out.splits.length + 1).toString();
  final Rect srect = horiz
      ? Rect('', '', rx + a, ry, m.splitW, rh)
      : Rect('', '', rx, ry + a, rw, m.splitW);
  out.splits.add(Split(sid, node.axis, ratio, Rect('', '', rx, ry, rw, rh), srect, avail));
  if (horiz) {
    _walk(sc, m, node.children[0], rx, ry, a, rh, ratios, out);
    _push(out, 'splitter.$sid', 'splitter', srect.x, srect.y, srect.w, srect.h);
    _walk(sc, m, node.children[1], rx + a + m.splitW, ry, avail - a, rh, ratios, out);
  } else {
    _walk(sc, m, node.children[0], rx, ry, rw, a, ratios, out);
    _push(out, 'splitter.$sid', 'splitter', srect.x, srect.y, srect.w, srect.h);
    _walk(sc, m, node.children[1], rx, ry + a + m.splitW, rw, avail - a, ratios, out);
  }
}

bool _inside(Rect r, int x, int y) => x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h;

Rect? _find(LayoutResult l, String id) {
  for (final r in l.rects) {
    if (r.id == id) return r;
  }
  return null;
}

/// Returns the first matching token in normative priority order.
String hitTest(Scene sc, LayoutResult l, int x, int y, String state, int menuOpen) {
  if (menuOpen != 0) {
    final menu = _find(l, 'menu');
    if (menu != null && _inside(menu, x, y)) {
      for (var i = 0; i < sc.menuItems.length; i++) {
        final it = _find(l, 'menu.$i');
        if (it != null && _inside(it, x, y)) return 'menu.$i';
      }
      return 'menu';
    }
  }
  if (state == 'normal' && x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
    const e = resizeEdge;
    final lft = x < e;
    final rgt = x >= sc.w - e;
    final top = y < e;
    final bot = y >= sc.h - e;
    if (top && lft) return 'resize.nw';
    if (top && rgt) return 'resize.ne';
    if (bot && lft) return 'resize.sw';
    if (bot && rgt) return 'resize.se';
    if (top) return 'resize.n';
    if (bot) return 'resize.s';
    if (lft) return 'resize.w';
    if (rgt) return 'resize.e';
  }
  for (final id in const <String>['button.close', 'button.max', 'button.min']) {
    final r = _find(l, id);
    if (r != null && _inside(r, x, y)) return id;
  }
  for (var i = 0; i < sc.tabs.length; i++) {
    final c = _find(l, 'tabclose.$i');
    if (c != null && _inside(c, x, y)) return 'tabclose.$i';
    final t = _find(l, 'tab.$i');
    if (t != null && _inside(t, x, y)) return 'tab.$i';
  }
  for (final s in l.splits) {
    if (_inside(s.srect, x, y)) return 'splitter.${s.id}';
  }
  for (final r in l.rects) {
    if (r.role == 'panelheader' && _inside(r, x, y)) {
      return 'panelheader.${r.id.substring(12)}';
    }
  }
  final ts = _find(l, 'tabstrip');
  if (ts != null && _inside(ts, x, y)) return 'tabstrip';
  final tb = _find(l, 'titlebar');
  if (tb != null && _inside(tb, x, y)) return 'caption';
  final sb = _find(l, 'statusbar');
  if (sb != null && _inside(sb, x, y)) return 'statusbar';
  if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return 'client';
  return 'outside';
}

/// Interaction state after all events.
class RunState {
  int active;
  String state;
  int activeTab;
  int menu;
  RunState(this.active, this.state, this.activeTab, this.menu);
}

/// Canonical result of a scene plus its events.
class RunResult {
  final List<String> lines;
  final RunState state;
  final Map<String, int> ratios;
  final List<String> ops;
  final LayoutResult layout;
  RunResult(this.lines, this.state, this.ratios, this.ops, this.layout);
}

class _Drag {
  final String mode;
  final String edge;
  final String sid;
  int lastX;
  int lastY;
  bool snapped = false;
  _Drag(this.mode, this.edge, this.sid, this.lastX, this.lastY);
}

/// Executes the interaction state machine of section 6.
RunResult run(Scene sc, List<Ev> events) {
  final work = sc.clone();
  final l0 = layoutScene(work);
  final hits = <String>[];
  for (final h in sc.hits) {
    hits.add(hitTest(work, l0, h[0], h[1], work.state, work.menuOpen));
  }

  final st = RunState(sc.active, sc.state, sc.activeTab, sc.menuOpen);
  final ratios = <String, int>{};
  for (final s in l0.splits) {
    ratios[s.id] = s.ratio;
  }
  final ops = <String>[];
  _Drag? drag;
  var hover = '';
  var hasHover = false;
  final w = sc.w;

  for (final e in events) {
    final x = atoi(e.a);
    final y = atoi(e.b);
    switch (e.type) {
      case 'down':
        var tok = hitTest(work, layoutScene(work, ratios), x, y, st.state, st.menu);
        if (st.active == 0) {
          st.active = 1;
          ops.add('activate');
        }
        if (st.menu != 0 && !tok.startsWith('menu')) {
          st.menu = 0;
          ops.add('menu.close');
          tok = hitTest(work, layoutScene(work, ratios), x, y, st.state, st.menu);
        }
        if (tok == 'caption' || tok == 'tabstrip') {
          drag = _Drag('move', '', '', x, y);
          ops.add('drag.start move');
        } else if (tok.startsWith('resize.')) {
          final edge = tok.substring(7);
          drag = _Drag('resize', edge, '', x, y);
          ops.add('resize.start $edge');
        } else if (tok == 'button.min') {
          st.state = 'minimized';
          ops.add('minimize');
        } else if (tok == 'button.max') {
          if (st.state == 'maximized') {
            st.state = 'normal';
            ops.add('restore');
          } else {
            st.state = 'maximized';
            ops.add('maximize');
          }
        } else if (tok == 'button.close') {
          ops.add('close');
        } else if (tok.startsWith('tabclose.')) {
          final i = atoi(tok.substring(9));
          ops.add('close-tab $i');
          if (i >= 0 && i < work.tabs.length) work.tabs.removeAt(i);
          final last = work.tabs.length - 1 < 0 ? 0 : work.tabs.length - 1;
          st.activeTab = clampInt(st.activeTab, 0, last);
          if (work.tabs.isEmpty) ops.add('close');
        } else if (tok.startsWith('tab.')) {
          st.activeTab = atoi(tok.substring(4));
          ops.add('activate-tab ${st.activeTab}');
        } else if (tok.startsWith('splitter.')) {
          final sid = tok.substring(9);
          drag = _Drag('splitter', '', sid, x, y);
          ops.add('splitter.start $sid');
        } else if (tok.startsWith('panelheader.')) {
          ops.add('panel.drag ${tok.substring(12)}');
        } else if (tok.startsWith('menu.')) {
          ops.add('menu.command ${tok.substring(5)}');
          st.menu = 0;
        }
        break;
      case 'move':
        final d = drag;
        if (d != null) {
          if (d.mode == 'move') {
            final dx = x - d.lastX;
            final dy = y - d.lastY;
            d.lastX = x;
            d.lastY = y;
            ops.add('window.move $dx $dy');
            if (!d.snapped) {
              if (y <= 6) {
                ops.add('snap.top');
                d.snapped = true;
              } else if (x <= 6) {
                ops.add('snap.left');
                d.snapped = true;
              } else if (x >= w - 6) {
                ops.add('snap.right');
                d.snapped = true;
              }
            }
          } else if (d.mode == 'resize') {
            final dx = x - d.lastX;
            final dy = y - d.lastY;
            d.lastX = x;
            d.lastY = y;
            ops.add('resize ${d.edge} $dx $dy');
          } else if (d.mode == 'splitter') {
            final lc = layoutScene(work, ratios);
            Split? sp;
            for (final s in lc.splits) {
              if (s.id == d.sid) sp = s;
            }
            if (sp != null) {
              final pos = sp.axis == 'h' ? x - sp.rect.x : y - sp.rect.y;
              final ratio =
                  clampInt(floorDiv(1000 * pos + floorDiv(sp.avail, 2), sp.avail), 200, 800);
              ratios[d.sid] = ratio;
              ops.add('splitter ${d.sid} $ratio');
            }
          } else {
            final tok = hitTest(work, layoutScene(work, ratios), x, y, st.state, st.menu);
            if (!hasHover || tok != hover) {
              hover = tok;
              hasHover = true;
              ops.add('hover $tok');
            }
          }
        } else {
          final tok = hitTest(work, layoutScene(work, ratios), x, y, st.state, st.menu);
          if (!hasHover || tok != hover) {
            hover = tok;
            hasHover = true;
            ops.add('hover $tok');
          }
        }
        break;
      case 'up':
        if (drag != null) {
          final name = drag!.mode == 'move' ? 'drag' : drag!.mode;
          drag = null;
          ops.add('$name.end');
        }
        break;
      case 'dbl':
        final tok = hitTest(work, layoutScene(work, ratios), x, y, st.state, st.menu);
        if (tok == 'caption' || tok == 'tabstrip') {
          if (st.state == 'maximized') {
            st.state = 'normal';
            ops.add('restore');
          } else {
            st.state = 'maximized';
            ops.add('maximize');
          }
        }
        break;
      case 'key':
        if (e.a == 'Escape' && st.menu != 0) {
          st.menu = 0;
          ops.add('menu.close');
        } else if (e.a == 'F11') {
          if (st.state == 'maximized') {
            st.state = 'normal';
            ops.add('restore');
          } else {
            st.state = 'maximized';
            ops.add('maximize');
          }
        }
        break;
    }
  }

  final l = layoutScene(work, ratios);
  final lines = <String>[];
  for (final r in l.rects) {
    lines.add('L ${r.id} ${r.role} ${r.x} ${r.y} ${r.w} ${r.h}');
  }
  for (var i = 0; i < sc.hits.length; i++) {
    lines.add('H ${sc.hits[i][0]} ${sc.hits[i][1]} ${hits[i]}');
  }
  for (final o in ops) {
    lines.add('O $o');
  }
  final rat = l.splits.isEmpty
      ? '-'
      : l.splits.map((s) => '${s.id}:${ratios[s.id] ?? 0}').join(';');
  lines.add('S active=${st.active != 0 ? 1 : 0} state=${st.state} tab=${st.activeTab} '
      'menu=${st.menu} ratios=$rat');
  return RunResult(lines, st, ratios, ops, l);
}

/// Renders the byte-exact canonical output of section 8.
String canonical(Scene sc, List<Ev> events, String lang) {
  final res = run(sc, events);
  final buf = StringBuffer();
  buf.write(specVersion);
  buf.write(' ');
  buf.write(lang);
  buf.write('\n');
  for (final l in res.lines) {
    buf.write(l);
    buf.write('\n');
  }
  buf.write('END\n');
  return buf.toString();
}
