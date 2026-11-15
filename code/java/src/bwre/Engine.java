package bwre;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * BWRE/1 interaction state machine and canonical output (SPEC §6, §8).
 *
 * The state machine is pure: it never touches a window system. A native front end
 * (see SwingDemo) feeds the same hits into the same drag/split logic.
 */
public final class Engine {
    public static final String SPEC = "BWRE/1";

    public record Event(String type, String a, String b, String c) {}

    public record Result(List<String> lines, boolean active, String state, int activeTab, int menu,
                         Map<String, Integer> ratios, List<String> ops) {}

    private static final class Drag {
        final String mode;      // move | resize | splitter
        final String edge;      // resize edge or splitter id
        int lastX, lastY;
        boolean snapped;

        Drag(String mode, String edge, int x, int y) {
            this.mode = mode;
            this.edge = edge;
            this.lastX = x;
            this.lastY = y;
        }
    }

    private Engine() {}

    /** Decimal string to integer permille (720 = 0.72); never uses float rounding. */
    public static int permille(String raw) {
        String s = raw.trim();
        boolean neg = false;
        if (s.startsWith("-")) { neg = true; s = s.substring(1); }
        int dot = s.indexOf('.');
        String ip = dot < 0 ? s : s.substring(0, dot);
        String fp = dot < 0 ? "" : s.substring(dot + 1);
        if (ip.isEmpty()) ip = "0";
        while (fp.length() < 3) fp = fp + "0";
        fp = fp.substring(0, 3);
        int v = Integer.parseInt(ip) * 1000 + Integer.parseInt(fp);
        return neg ? -v : v;
    }

    public static List<Event> parseEvents(String text) {
        List<Event> ev = new ArrayList<>();
        for (String raw : text.split("\r?\n", -1)) {
            String line = raw.strip();
            if (line.isEmpty() || line.startsWith("#")) continue;
            List<String> t = Tokenizer.tokenize(line);
            if (t.isEmpty()) continue;
            ev.add(new Event(t.get(0), at(t, 1), at(t, 2), at(t, 3)));
        }
        return ev;
    }

    private static String at(List<String> t, int i) { return i < t.size() ? t.get(i) : null; }

    private static int intOr(String s) {
        if (s == null) return 0;
        try { return Integer.parseInt(s.trim()); } catch (NumberFormatException ex) { return 0; }
    }

    public static Result run(Scene sc, List<Event> events) {
        Layout.Result initial = Layout.compute(sc, null);

        // H lines are always taken against the initial layout and the scene's own state.
        List<String> hitLines = new ArrayList<>();
        for (int[] h : sc.hits) {
            hitLines.add("H " + h[0] + " " + h[1] + " " + HitTest.hit(sc, initial, h[0], h[1], sc.state, sc.menuOpen));
        }

        boolean active = sc.active != 0;
        String state = sc.state;
        int activeTab = sc.activeTab;
        int menu = sc.menuOpen;
        Map<String, Integer> ratios = new LinkedHashMap<>();
        for (Layout.Split s : initial.splits()) ratios.put(s.id(), s.ratio());

        List<String> ops = new ArrayList<>();
        Drag drag = null;
        String hover = null;
        int W = sc.w;

        for (Event e : events) {
            int x = intOr(e.a());
            int y = intOr(e.b());
            switch (e.type()) {
                case "down" -> {
                    String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu);
                    if (!active) { active = true; ops.add("activate"); }
                    if (menu != 0 && !tok.startsWith("menu")) {
                        menu = 0;
                        ops.add("menu.close");
                        tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu);
                    }
                    if (tok.equals("caption") || tok.equals("tabstrip")) {
                        drag = new Drag("move", null, x, y);
                        ops.add("drag.start move");
                    } else if (tok.startsWith("resize.")) {
                        drag = new Drag("resize", tok.substring(7), x, y);
                        ops.add("resize.start " + drag.edge);
                    } else if (tok.equals("button.min")) {
                        state = "minimized";
                        ops.add("minimize");
                    } else if (tok.equals("button.max")) {
                        if (state.equals("maximized")) { state = "normal"; ops.add("restore"); }
                        else { state = "maximized"; ops.add("maximize"); }
                    } else if (tok.equals("button.close")) {
                        ops.add("close");
                    } else if (tok.startsWith("tabclose.")) {
                        int i = intOr(tok.substring(9));
                        ops.add("close-tab " + i);
                        if (i >= 0 && i < sc.tabs.size()) sc.tabs.remove(i);
                        activeTab = Layout.clamp(activeTab, 0, Math.max(0, sc.tabs.size() - 1));
                        if (sc.tabs.isEmpty()) ops.add("close");
                    } else if (tok.startsWith("tab.")) {
                        activeTab = intOr(tok.substring(4));
                        ops.add("activate-tab " + activeTab);
                    } else if (tok.startsWith("splitter.")) {
                        String sid = tok.substring(9);
                        drag = new Drag("splitter", sid, x, y);
                        ops.add("splitter.start " + sid);
                    } else if (tok.startsWith("panelheader.")) {
                        ops.add("panel.drag " + tok.substring(12));
                    } else if (tok.startsWith("menu.")) {
                        ops.add("menu.command " + tok.substring(5));
                        menu = 0;
                    }
                }
                case "move" -> {
                    if (drag != null && drag.mode.equals("move")) {
                        int dx = x - drag.lastX, dy = y - drag.lastY;
                        drag.lastX = x;
                        drag.lastY = y;
                        ops.add("window.move " + dx + " " + dy);
                        if (!drag.snapped) {
                            // Snap latch: only the first matching edge per drag fires.
                            if (y <= 6) { ops.add("snap.top"); drag.snapped = true; }
                            else if (x <= 6) { ops.add("snap.left"); drag.snapped = true; }
                            else if (x >= W - 6) { ops.add("snap.right"); drag.snapped = true; }
                        }
                    } else if (drag != null && drag.mode.equals("resize")) {
                        int dx = x - drag.lastX, dy = y - drag.lastY;
                        drag.lastX = x;
                        drag.lastY = y;
                        ops.add("resize " + drag.edge + " " + dx + " " + dy);
                    } else if (drag != null && drag.mode.equals("splitter")) {
                        Layout.Split sp = null;
                        for (Layout.Split s : Layout.compute(sc, ratios).splits()) {
                            if (s.id().equals(drag.edge)) sp = s;
                        }
                        if (sp != null) {
                            // The reference measures from the split's PARENT origin (not the splitter
                            // rect); the golden files encode that behaviour, so a port must match it.
                            int pos = sp.axis().equals("h") ? x - sp.parent().x() : y - sp.parent().y();
                            int ratio = Layout.clamp(
                                    Math.floorDiv(1000 * pos + Math.floorDiv(sp.avail(), 2), sp.avail()), 200, 800);
                            ratios.put(drag.edge, ratio);
                            ops.add("splitter " + drag.edge + " " + ratio);
                        }
                    } else {
                        String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu);
                        if (!tok.equals(hover)) { hover = tok; ops.add("hover " + tok); }
                    }
                }
                case "up" -> {
                    if (drag != null) {
                        ops.add((drag.mode.equals("move") ? "drag" : drag.mode) + ".end");
                        drag = null;
                    }
                }
                case "dbl" -> {
                    String tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu);
                    if (tok.equals("caption") || tok.equals("tabstrip")) {
                        if (state.equals("maximized")) { state = "normal"; ops.add("restore"); }
                        else { state = "maximized"; ops.add("maximize"); }
                    }
                }
                case "key" -> {
                    if ("Escape".equals(e.a()) && menu != 0) {
                        menu = 0;
                        ops.add("menu.close");
                    } else if ("F11".equals(e.a())) {
                        if (state.equals("maximized")) { state = "normal"; ops.add("restore"); }
                        else { state = "maximized"; ops.add("maximize"); }
                    }
                }
                default -> { /* unknown events are ignored */ }
            }
        }

        Layout.Result last = Layout.compute(sc, ratios);
        List<String> lines = new ArrayList<>();
        for (Layout.Rect r : last.rects()) {
            lines.add("L " + r.id() + " " + r.role() + " " + r.x() + " " + r.y() + " " + r.w() + " " + r.h());
        }
        lines.addAll(hitLines);
        for (String o : ops) lines.add("O " + o);
        StringBuilder rat = new StringBuilder();
        for (Layout.Split s : last.splits()) {
            if (rat.length() > 0) rat.append(';');
            rat.append(s.id()).append(':').append(ratios.get(s.id()));
        }
        if (rat.length() == 0) rat.append('-');
        lines.add("S active=" + (active ? 1 : 0) + " state=" + state + " tab=" + activeTab
                + " menu=" + menu + " ratios=" + rat);
        return new Result(lines, active, state, activeTab, menu, ratios, ops);
    }

    public static String canonical(Scene sc, List<Event> events, String lang) {
        Result res = run(sc, events);
        StringBuilder sb = new StringBuilder();
        sb.append(SPEC).append(' ').append(lang).append('\n');
        for (String l : res.lines()) sb.append(l).append('\n');
        sb.append("END\n");
        return sb.toString();
    }
}
