package bwre

import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path

/** Line tokenizer for .scene / .events (SPEC §2): whitespace separated, "..." quoted, backslash escapes. */
class Tokenizer {
    static List<String> tokenize(String line) {
        List<String> out = []
        int i = 0
        int n = line.length()
        while (i < n) {
            while (i < n && Character.isWhitespace(line.charAt(i))) i++
            if (i >= n) break
            if (line.charAt(i) == (char) '"') {
                i++
                StringBuilder sb = new StringBuilder()
                while (i < n && line.charAt(i) != (char) '"') {
                    if (line.charAt(i) == (char) '\\' && i + 1 < n) i++
                    sb.append(line.charAt(i))
                    i++
                }
                i++
                out.add(sb.toString())
            } else {
                int start = i
                while (i < n && !Character.isWhitespace(line.charAt(i))) i++
                out.add(line.substring(start, i))
            }
        }
        return out
    }
}

/** A dock tree node: a panel leaf or a split with exactly two children. */
class DockNode {
    String kind        // 'panel' | 'h' | 'v'
    String name        // panel leaf only
    int ratio          // split only, permille
    List<DockNode> children = []

    static DockNode panel(String name) {
        DockNode d = new DockNode(kind: 'panel', name: name)
        return d
    }

    static DockNode split(String axis, int ratio) {
        DockNode d = new DockNode(kind: axis, ratio: ratio)
        return d
    }
}

/** Parsed .scene document: geometry, theme tokens, dock tree, tabs, menu, probe points (SPEC §2, §3). */
class Scene {
    static final Map<String, String> DEFAULTS = [
        bg: '#1b1b1b', chrome: '#2b2b2b', border: '#0e0e0e', text: '#d6d6d6',
        accent: '#2d7ff9', panel: '#232323', panelHeader: '#2f2f2f',
        tabActive: '#3a3a3a', tabIdle: '#262626', btnHover: '#3f3f3f',
        radius: '8', titleH: '40', tabH: '32', panelH: '28',
        statusH: '24', splitW: '6', btnW: '46'
    ] as LinkedHashMap

    String id = 'scene'
    int w = 800
    int h = 600
    double dpi = 1.0d
    String state = 'normal'
    int active = 1
    String title = 'BWRE'
    Map<String, String> theme = new LinkedHashMap<String, String>(DEFAULTS)
    DockNode dock
    List<String> tabs = []
    int activeTab = 0
    int menuOpen = 0
    List<String> menuItems = []
    List<int[]> hits = []

    static Scene parse(String text) {
        Scene sc = new Scene()
        List<DockNode> stack = []
        for (String raw : text.split('\r?\n', -1)) {
            String line = raw.trim()
            if (line.isEmpty() || line.startsWith('#')) continue
            List<String> t = Tokenizer.tokenize(line)
            if (t.isEmpty()) continue
            String head = t.get(0)
            if (head == 'scene') {
                sc.id = t.get(1)
                sc.w = Integer.parseInt(t.get(2))
                sc.h = Integer.parseInt(t.get(3))
                sc.dpi = Double.parseDouble(t.get(4))
                sc.state = t.get(5)
                sc.active = Integer.parseInt(t.get(6))
                if (t.size() > 7) sc.title = t.get(7)
            } else if (head == 'theme') {
                for (int i = 1; i < t.size(); i++) {
                    String kv = t.get(i)
                    int p = kv.indexOf((int) ('=' as char))
                    if (p > 0) sc.theme.put(kv.substring(0, p), kv.substring(p + 1))
                }
            } else if (head == 'dock') {
                int depth = Integer.parseInt(t.get(1))
                String kind = t.get(2)
                DockNode node = (kind == 'panel')
                        ? DockNode.panel(t.get(3))
                        : DockNode.split(kind, Engine.permille(t.get(3)))
                while (stack.size() > depth) stack.remove(stack.size() - 1)
                if (depth == 0) {
                    sc.dock = node
                } else {
                    DockNode parent = (depth - 1 < stack.size()) ? stack.get(depth - 1) : null
                    if (!(parent instanceof DockNode) || parent.kind == 'panel')
                        throw new IllegalStateException('dock: bad parent depth ' + depth)
                    parent.children.add(node)
                }
                while (stack.size() <= depth) stack.add(null)
                stack.set(depth, node)
            } else if (head == 'tabs') {
                sc.tabs.clear()
                for (int i = 2; i < t.size(); i++) sc.tabs.add(t.get(i))
            } else if (head == 'active') {
                sc.activeTab = Integer.parseInt(t.get(1))
            } else if (head == 'menu') {
                sc.menuOpen = Integer.parseInt(t.get(1))
                sc.menuItems.clear()
                for (int i = 3; i < t.size(); i++) sc.menuItems.add(t.get(i))
            } else if (head == 'hits') {
                sc.hits.clear()
            } else if (head == 'hit') {
                sc.hits.add([Integer.parseInt(t.get(1)), Integer.parseInt(t.get(2))] as int[])
            }
            // unknown directives are ignored
        }
        return sc
    }
}

/**
 * Deterministic integer layout (SPEC §4). Split sizes are
 * floor((avail * permille + 500) / 1000), clamped to keep MIN_CHILD on both sides.
 */
class Layout {
    static final int MIN_CHILD = 120

    static class Metrics {
        int titleH, tabH, panelH, statusH, splitW, btnW, radius
    }

    /** Plain geometry used while walking the dock tree (never emitted). */
    static class Box {
        int x, y, w, h

        Box(int x, int y, int w, int h) {
            this.x = x; this.y = y; this.w = w; this.h = h
        }

        boolean inside(int px, int py) { px >= x && py >= y && px < x + w && py < y + h }
    }

    /** An emitted rect: "L <id> <role> <x> <y> <w> <h>". */
    static class Rect {
        String id, role
        int x, y, w, h

        Rect(String id, String role, int x, int y, int w, int h) {
            this.id = id; this.role = role; this.x = x; this.y = y; this.w = w; this.h = h
        }

        boolean inside(int px, int py) { px >= x && py >= y && px < x + w && py < y + h }
    }

    /** A split captured during the walk: rect is the splitter rect, parent the split's rect. */
    static class Split {
        String id, axis
        int ratio
        Box parent, rect
        int avail

        Split(String id, String axis, int ratio, Box parent, Box rect, int avail) {
            this.id = id; this.axis = axis; this.ratio = ratio
            this.parent = parent; this.rect = rect; this.avail = avail
        }
    }

    static class Result {
        List<Rect> rects
        List<Split> splits
        Metrics metrics

        Result(List<Rect> rects, List<Split> splits, Metrics metrics) {
            this.rects = rects; this.splits = splits; this.metrics = metrics
        }
    }

    static int clamp(int v, int lo, int hi) { v < lo ? lo : (v > hi ? hi : v) }

    static int intToken(Scene sc, String key) {
        String v = sc.theme.get(key)
        if (v == null) throw new IllegalStateException('theme token missing: ' + key)
        return Integer.parseInt(v.trim())
    }

    static Metrics metrics(Scene sc) {
        Metrics m = new Metrics()
        m.titleH = intToken(sc, 'titleH')
        m.tabH = intToken(sc, 'tabH')
        m.panelH = intToken(sc, 'panelH')
        m.statusH = intToken(sc, 'statusH')
        m.splitW = intToken(sc, 'splitW')
        m.btnW = intToken(sc, 'btnW')
        m.radius = intToken(sc, 'radius')
        return m
    }

    static Result compute(Scene sc, Map<String, Integer> ratios) {
        int W = sc.w
        int H = sc.h
        Metrics m = metrics(sc)
        List<Rect> rects = []
        List<Split> splits = []

        rects.add(new Rect('frame', 'frame', 0, 0, W, H))
        rects.add(new Rect('titlebar', 'titlebar', 0, 0, W, m.titleH))
        int bw = m.btnW
        rects.add(new Rect('button.min', 'button', W - 3 * bw, 0, bw, m.titleH))
        rects.add(new Rect('button.max', 'button', W - 2 * bw, 0, bw, m.titleH))
        rects.add(new Rect('button.close', 'button', W - bw, 0, bw, m.titleH))
        rects.add(new Rect('tabstrip', 'tabstrip', 0, m.titleH, W, m.tabH))

        // 60 + 7 px per code point, clamped to [120, 220], truncated at W-8.
        int tx = 8
        for (int i = 0; i < sc.tabs.size(); i++) {
            String label = sc.tabs.get(i)
            int cp = label.codePointCount(0, label.length())
            int tw = clamp(60 + 7 * cp, 120, 220)
            if (tx + tw > W - 8) tw = Math.max(0, W - 8 - tx)
            int ty = m.titleH
            rects.add(new Rect('tab.' + i, 'tab', tx, ty, tw, m.tabH))
            int cy = ty + Math.floorDiv(m.tabH - 16, 2)
            rects.add(new Rect('tabclose.' + i, 'tabclose', tx + tw - 24, cy, 16, 16))
            tx += tw + 2
        }

        rects.add(new Rect('statusbar', 'statusbar', 0, H - m.statusH, W, m.statusH))
        int dy = m.titleH + m.tabH
        int dh = H - dy - m.statusH
        rects.add(new Rect('docarea', 'docarea', 0, dy, W, dh))

        if (sc.dock != null) walk(sc.dock, new Box(0, dy, W, dh), rects, splits, m, ratios)

        if (sc.menuOpen != 0) {
            int mh = 32
            int mw = 200
            rects.add(new Rect('menu', 'menu', 8, m.titleH, mw, mh * sc.menuItems.size()))
            for (int i = 0; i < sc.menuItems.size(); i++) {
                rects.add(new Rect('menu.' + i, 'menuitem', 8, m.titleH + i * mh, mw, mh))
            }
        }
        return new Result(rects, splits, m)
    }

    private static void walk(DockNode node, Box r, List<Rect> rects, List<Split> splits,
                             Metrics m, Map<String, Integer> ratios) {
        if (node.kind == 'panel') {
            rects.add(new Rect('panel.' + node.name, 'panel', r.x, r.y, r.w, r.h))
            rects.add(new Rect('panelheader.' + node.name, 'panelheader', r.x, r.y, r.w, m.panelH))
            return
        }
        boolean horiz = node.kind == 'h'
        int avail = (horiz ? r.w : r.h) - m.splitW
        String sid = String.valueOf(splits.size() + 1)
        int ratio = (ratios != null && ratios.containsKey(sid)) ? ratios.get(sid) : node.ratio
        int a = Math.floorDiv(avail * ratio + 500, 1000)
        a = clamp(a, Math.min(MIN_CHILD, avail), avail - Math.min(MIN_CHILD, avail))
        Box aBox = horiz ? new Box(r.x, r.y, a, r.h) : new Box(r.x, r.y, r.w, a)
        Box sBox = horiz ? new Box(r.x + a, r.y, m.splitW, r.h) : new Box(r.x, r.y + a, r.w, m.splitW)
        Box bBox = horiz ? new Box(r.x + a + m.splitW, r.y, avail - a, r.h)
                : new Box(r.x, r.y + a + m.splitW, r.w, avail - a)
        // Register before walking children so nested splitters get the higher ids.
        splits.add(new Split(sid, node.kind, ratio, r, sBox, avail))
        walk(node.children.get(0), aBox, rects, splits, m, ratios)
        rects.add(new Rect('splitter.' + sid, 'splitter', sBox.x, sBox.y, sBox.w, sBox.h))
        walk(node.children.get(1), bBox, rects, splits, m, ratios)
    }
}

/** Hit-test in the normative priority order (SPEC §5). Rects are half-open. */
class HitTest {
    static final int RESIZE = 6

    private static Layout.Rect find(Layout.Result lay, String id) {
        for (Layout.Rect r : lay.rects) if (r.id == id) return r
        return null
    }

    static String hit(Scene sc, Layout.Result lay, int x, int y, String state, int menuOpen) {
        if (menuOpen != 0) {
            Layout.Rect menu = find(lay, 'menu')
            if (menu != null && menu.inside(x, y)) {
                for (int i = 0; i < sc.menuItems.size(); i++) {
                    Layout.Rect it = find(lay, 'menu.' + i)
                    if (it != null && it.inside(x, y)) return 'menu.' + i
                }
                return 'menu'
            }
        }
        if (state == 'normal') {
            int e = RESIZE
            if (x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
                boolean l = x < e
                boolean r = x >= sc.w - e
                boolean t = y < e
                boolean b = y >= sc.h - e
                if (t && l) return 'resize.nw'
                if (t && r) return 'resize.ne'
                if (b && l) return 'resize.sw'
                if (b && r) return 'resize.se'
                if (t) return 'resize.n'
                if (b) return 'resize.s'
                if (l) return 'resize.w'
                if (r) return 'resize.e'
            }
        }
        for (String id : ['button.close', 'button.max', 'button.min']) {
            Layout.Rect r = find(lay, id)
            if (r != null && r.inside(x, y)) return id
        }
        for (int i = 0; i < sc.tabs.size(); i++) {
            Layout.Rect c = find(lay, 'tabclose.' + i)
            if (c != null && c.inside(x, y)) return 'tabclose.' + i
            Layout.Rect t = find(lay, 'tab.' + i)
            if (t != null && t.inside(x, y)) return 'tab.' + i
        }
        for (Layout.Split s : lay.splits) if (s.rect.inside(x, y)) return 'splitter.' + s.id
        for (Layout.Rect r : lay.rects) {
            if (r.role == 'panelheader' && r.inside(x, y)) return 'panelheader.' + r.id.substring(12)
        }
        Layout.Rect ts = find(lay, 'tabstrip')
        if (ts != null && ts.inside(x, y)) return 'tabstrip'
        Layout.Rect tb = find(lay, 'titlebar')
        if (tb != null && tb.inside(x, y)) return 'caption'
        Layout.Rect sb = find(lay, 'statusbar')
        if (sb != null && sb.inside(x, y)) return 'statusbar'
        if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return 'client'
        return 'outside'
    }
}

/**
 * BWRE/1 interaction state machine and canonical output (SPEC §6, §8).
 * Pure: no window system involved, so a GUI front end can drive the same logic.
 */
class Engine {
    static final String SPEC = 'BWRE/1'

    static class Event {
        String type, a, b, c

        Event(String type, String a, String b, String c) {
            this.type = type; this.a = a; this.b = b; this.c = c
        }
    }

    static class Result {
        List<String> lines
        boolean active
        String state
        int activeTab
        int menu
        Map<String, Integer> ratios
        List<String> ops
    }

    private static class Drag {
        String mode      // move | resize | splitter
        String edge      // resize edge or splitter id
        int lastX, lastY
        boolean snapped

        Drag(String mode, String edge, int x, int y) {
            this.mode = mode; this.edge = edge; this.lastX = x; this.lastY = y
        }
    }

    /** Decimal string to integer permille (720 = 0.72); never uses float rounding. */
    static int permille(String raw) {
        String s = raw.trim()
        boolean neg = false
        if (s.startsWith('-')) { neg = true; s = s.substring(1) }
        int dot = s.indexOf((int) ('.' as char))
        String ip = dot < 0 ? s : s.substring(0, dot)
        String fp = dot < 0 ? '' : s.substring(dot + 1)
        if (ip.isEmpty()) ip = '0'
        while (fp.length() < 3) fp = fp + '0'
        fp = fp.substring(0, 3)
        int v = Integer.parseInt(ip) * 1000 + Integer.parseInt(fp)
        return neg ? -v : v
    }

    static List<Event> parseEvents(String text) {
        List<Event> ev = []
        for (String raw : text.split('\r?\n', -1)) {
            String line = raw.trim()
            if (line.isEmpty() || line.startsWith('#')) continue
            List<String> t = Tokenizer.tokenize(line)
            if (t.isEmpty()) continue
            ev.add(new Event(t.get(0), at(t, 1), at(t, 2), at(t, 3)))
        }
        return ev
    }

    private static String at(List<String> t, int i) { i < t.size() ? t.get(i) : null }

    private static int intOr(String s) {
        if (s == null) return 0
        try { return Integer.parseInt(s.trim()) } catch (NumberFormatException ex) { return 0 }
    }

    static Result run(Scene sc, List<Event> events) {
        Layout.Result initial = Layout.compute(sc, null)

        // H lines are always taken against the initial layout and the scene's own state.
        List<String> hitLines = []
        for (int[] h : sc.hits) {
            hitLines.add('H ' + h[0] + ' ' + h[1] + ' ' + HitTest.hit(sc, initial, h[0], h[1], sc.state, sc.menuOpen))
        }

        boolean active = sc.active != 0
        String state = sc.state
        int activeTab = sc.activeTab
        int menu = sc.menuOpen
        Map<String, Integer> ratios = new LinkedHashMap<String, Integer>()
        for (Layout.Split s : initial.splits) ratios.put(s.id, s.ratio)

        List<String> ops = []
        Drag drag = null
        String hover = null
        int W = sc.w

        for (Event e : events) {
            int x = intOr(e.a)
            int y = intOr(e.b)
            if (e.type == 'down') {
                String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                if (!active) { active = true; ops.add('activate') }
                if (menu != 0 && !tok.startsWith('menu')) {
                    menu = 0
                    ops.add('menu.close')
                    tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                }
                if (tok == 'caption' || tok == 'tabstrip') {
                    drag = new Drag('move', null, x, y)
                    ops.add('drag.start move')
                } else if (tok.startsWith('resize.')) {
                    drag = new Drag('resize', tok.substring(7), x, y)
                    ops.add('resize.start ' + drag.edge)
                } else if (tok == 'button.min') {
                    state = 'minimized'
                    ops.add('minimize')
                } else if (tok == 'button.max') {
                    if (state == 'maximized') { state = 'normal'; ops.add('restore') }
                    else { state = 'maximized'; ops.add('maximize') }
                } else if (tok == 'button.close') {
                    ops.add('close')
                } else if (tok.startsWith('tabclose.')) {
                    int i = intOr(tok.substring(9))
                    ops.add('close-tab ' + i)
                    if (i >= 0 && i < sc.tabs.size()) sc.tabs.remove(i)
                    activeTab = Layout.clamp(activeTab, 0, Math.max(0, sc.tabs.size() - 1))
                    if (sc.tabs.isEmpty()) ops.add('close')
                } else if (tok.startsWith('tab.')) {
                    activeTab = intOr(tok.substring(4))
                    ops.add('activate-tab ' + activeTab)
                } else if (tok.startsWith('splitter.')) {
                    String sid = tok.substring(9)
                    drag = new Drag('splitter', sid, x, y)
                    ops.add('splitter.start ' + sid)
                } else if (tok.startsWith('panelheader.')) {
                    ops.add('panel.drag ' + tok.substring(12))
                } else if (tok.startsWith('menu.')) {
                    ops.add('menu.command ' + tok.substring(5))
                    menu = 0
                }
            } else if (e.type == 'move') {
                if (drag != null && drag.mode == 'move') {
                    int dx = x - drag.lastX
                    int dy = y - drag.lastY
                    drag.lastX = x
                    drag.lastY = y
                    ops.add('window.move ' + dx + ' ' + dy)
                    if (!drag.snapped) {
                        // Snap latch: only the first matching edge per drag fires.
                        if (y <= 6) { ops.add('snap.top'); drag.snapped = true }
                        else if (x <= 6) { ops.add('snap.left'); drag.snapped = true }
                        else if (x >= W - 6) { ops.add('snap.right'); drag.snapped = true }
                    }
                } else if (drag != null && drag.mode == 'resize') {
                    int dx = x - drag.lastX
                    int dy = y - drag.lastY
                    drag.lastX = x
                    drag.lastY = y
                    ops.add('resize ' + drag.edge + ' ' + dx + ' ' + dy)
                } else if (drag != null && drag.mode == 'splitter') {
                    Layout.Split sp = null
                    for (Layout.Split s : Layout.compute(sc, ratios).splits) if (s.id == drag.edge) sp = s
                    if (sp != null) {
                        // The reference measures from the split's PARENT origin (not the splitter
                        // rect); the golden files encode that behaviour, so a port must match it.
                        int pos = sp.axis == 'h' ? x - sp.parent.x : y - sp.parent.y
                        int ratio = Layout.clamp(
                                Math.floorDiv(1000 * pos + Math.floorDiv(sp.avail, 2), sp.avail), 200, 800)
                        ratios.put(drag.edge, ratio)
                        ops.add('splitter ' + drag.edge + ' ' + ratio)
                    }
                } else {
                    String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                    if (tok != hover) { hover = tok; ops.add('hover ' + tok) }
                }
            } else if (e.type == 'up') {
                if (drag != null) {
                    ops.add((drag.mode == 'move' ? 'drag' : drag.mode) + '.end')
                    drag = null
                }
            } else if (e.type == 'dbl') {
                String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                if (tok == 'caption' || tok == 'tabstrip') {
                    if (state == 'maximized') { state = 'normal'; ops.add('restore') }
                    else { state = 'maximized'; ops.add('maximize') }
                }
            } else if (e.type == 'key') {
                if ('Escape' == e.a && menu != 0) {
                    menu = 0
                    ops.add('menu.close')
                } else if ('F11' == e.a) {
                    if (state == 'maximized') { state = 'normal'; ops.add('restore') }
                    else { state = 'maximized'; ops.add('maximize') }
                }
            }
            // unknown events are ignored
        }

        Layout.Result last = Layout.compute(sc, ratios)
        List<String> lines = []
        for (Layout.Rect r : last.rects) {
            lines.add('L ' + r.id + ' ' + r.role + ' ' + r.x + ' ' + r.y + ' ' + r.w + ' ' + r.h)
        }
        lines.addAll(hitLines)
        for (String o : ops) lines.add('O ' + o)
        StringBuilder rat = new StringBuilder()
        for (Layout.Split s : last.splits) {
            if (rat.length() > 0) rat.append((char) ';')
            rat.append(s.id).append((char) ':').append(ratios.get(s.id))
        }
        if (rat.length() == 0) rat.append((char) '-')
        lines.add('S active=' + (active ? 1 : 0) + ' state=' + state + ' tab=' + activeTab
                + ' menu=' + menu + ' ratios=' + rat.toString())

        Result res = new Result()
        res.lines = lines
        res.active = active
        res.state = state
        res.activeTab = activeTab
        res.menu = menu
        res.ratios = ratios
        res.ops = ops
        return res
    }

    static String canonical(Scene sc, List<Event> events, String lang) {
        Result res = run(sc, events)
        StringBuilder sb = new StringBuilder()
        sb.append(SPEC).append((char) ' ').append(lang).append((char) '\n')
        for (String l : res.lines) sb.append(l).append((char) '\n')
        sb.append('END\n')
        return sb.toString()
    }
}

/**
 * Thin CLI over the library (SPEC §1):
 *
 *   java -cp hub/groovy/bwre.jar bwre.Main --scene s.scene [--events e.events] [--lang groovy]
 *   java -cp hub/groovy/bwre.jar bwre.Main --self-test
 */
class Main {
    static void main(String[] argv) {
        String scenePath = null
        String eventsPath = null
        String lang = 'groovy'
        boolean selfTest = false
        for (int i = 0; i < argv.length; i++) {
            String a = argv[i]
            if (a == '--scene') { scenePath = argv[++i] }
            else if (a == '--events') { eventsPath = argv[++i] }
            else if (a == '--lang') { lang = argv[++i] }
            else if (a == '--self-test') { selfTest = true }
            // unknown flags are ignored
        }
        if (scenePath == null && !selfTest) {
            System.err.println('usage: bwre.Main --scene <path.scene> [--events <path.events>] [--lang <id>]')
            System.err.println('       bwre.Main --self-test')
            System.exit(2)
        }
        String sceneText = scenePath != null
                ? Files.readString(Path.of(scenePath), StandardCharsets.UTF_8)
                : SelfTest.SCENE
        Scene sc = Scene.parse(sceneText)
        List<Engine.Event> events = eventsPath != null
                ? Engine.parseEvents(Files.readString(Path.of(eventsPath), StandardCharsets.UTF_8))
                : []
        if (selfTest && scenePath == null) {
            System.err.println('self-test: ' + SelfTest.run(sc) + ' checks passed')
        }
        PrintStream out = new PrintStream(System.out, false, 'UTF-8')
        out.print(Engine.canonical(sc, events, lang))
        out.flush()
    }
}

/** Minimal in-process checks: permille parsing, split math, hit tokens, S line shape. */
class SelfTest {
    static final String SCENE = '''scene editor 1280 800 1.0 normal 1 "BWRE - Untitled-1.bwre"
theme bg=#1b1b1b chrome=#2b2b2b border=#0e0e0e text=#d6d6d6 accent=#2d7ff9 panel=#232323 panelHeader=#2f2f2f tabActive=#3a3a3a tabIdle=#262626 btnHover=#3f3f3f radius=8 titleH=40 tabH=32 panelH=28 statusH=24 splitW=6 btnW=46
dock 0 h 0.72
dock 1 panel documents
dock 1 v 0.58
dock 2 panel layers
dock 2 panel history
tabs 2 "Untitled-1.bwre" "poster-final.bwre"
active 0
menu 0 0
hits 4
hit 4 4
hit 640 20
hit 1210 20
hit 930 300
'''

    private static void check(boolean ok, String what) {
        if (!ok) throw new IllegalStateException('self-test failed: ' + what)
    }

    static int run(Scene sc) {
        int n = 0
        check(Engine.permille('0.72') == 720, 'permille 0.72'); n++
        check(Engine.permille('1') == 1000, 'permille 1'); n++
        check(Engine.permille('.5') == 500, 'permille .5'); n++
        check(Engine.permille('-0.125') == -125, 'permille -0.125'); n++

        Layout.Result lay = Layout.compute(sc, null)
        Layout.Rect doc = null
        for (Layout.Rect r : lay.rects) if (r.id == 'docarea') doc = r
        check(doc != null && doc.x == 0 && doc.y == 72 && doc.w == 1280 && doc.h == 704, 'docarea rect'); n++
        check(lay.splits.size() == 2, 'two splitters'); n++
        check(lay.splits.get(0).id == '1' && lay.splits.get(0).avail == 1274, 'splitter 1 avail'); n++
        check(lay.splits.get(0).parent.x == 0, 'splitter parent origin'); n++
        check(HitTest.hit(sc, lay, 4, 4, sc.state, sc.menuOpen) == 'resize.nw', 'corner hit'); n++
        check(HitTest.hit(sc, lay, 640, 20, sc.state, sc.menuOpen) == 'caption', 'caption hit'); n++
        check(HitTest.hit(sc, lay, 1210, 20, sc.state, sc.menuOpen) == 'button.close', 'close hit'); n++

        Engine.Result res = Engine.run(sc, [])
        check(res.state == 'normal' && res.activeTab == 0, 'initial state'); n++
        check(res.lines.get(res.lines.size() - 1).startsWith('S active=1 state=normal tab=0 menu=0 ratios=1:'), 'S line prefix'); n++
        return n
    }
}
