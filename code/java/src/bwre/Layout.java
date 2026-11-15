package bwre;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Deterministic integer layout (SPEC §4). Every split size is
 * floor((avail * permille + 500) / 1000) clamped to leave MIN_CHILD on both sides.
 * No floating point is used anywhere in this file.
 */
public final class Layout {
    public static final int MIN_CHILD = 120;

    public record Metrics(int titleH, int tabH, int panelH, int statusH, int splitW, int btnW, int radius) {}

    /** Plain geometry used while walking the dock tree (not emitted). */
    public record Box(int x, int y, int w, int h) {
        public boolean inside(int px, int py) { return px >= x && py >= y && px < x + w && py < y + h; }
    }

    /** An emitted layout rect: "L <id> <role> <x> <y> <w> <h>". */
    public record Rect(String id, String role, int x, int y, int w, int h) {
        public boolean inside(int px, int py) { return px >= x && py >= y && px < x + w && py < y + h; }
    }

    /** A split node captured during the walk; rect is the splitter rect, avail the usable span. */
    public record Split(String id, String axis, int ratio, Box parent, Box rect, int avail) {}

    public record Result(List<Rect> rects, List<Split> splits, Metrics metrics) {}

    private Layout() {}

    public static Metrics metrics(Scene sc) {
        return new Metrics(
                intToken(sc, "titleH"), intToken(sc, "tabH"), intToken(sc, "panelH"),
                intToken(sc, "statusH"), intToken(sc, "splitW"), intToken(sc, "btnW"),
                intToken(sc, "radius"));
    }

    private static int intToken(Scene sc, String key) {
        String v = sc.theme.get(key);
        if (v == null) throw new IllegalStateException("theme token missing: " + key);
        return Integer.parseInt(v.trim());
    }

    /**
     * Compute the full rect list in emission order.
     *
     * @param ratios optional override of split ratios by splitter id ("1", "2", ...); null = scene ratios
     */
    public static Result compute(Scene sc, Map<String, Integer> ratios) {
        int W = sc.w, H = sc.h;
        Metrics m = metrics(sc);
        List<Rect> rects = new ArrayList<>();
        List<Split> splits = new ArrayList<>();

        rects.add(new Rect("frame", "frame", 0, 0, W, H));
        rects.add(new Rect("titlebar", "titlebar", 0, 0, W, m.titleH()));
        int bw = m.btnW();
        rects.add(new Rect("button.min", "button", W - 3 * bw, 0, bw, m.titleH()));
        rects.add(new Rect("button.max", "button", W - 2 * bw, 0, bw, m.titleH()));
        rects.add(new Rect("button.close", "button", W - bw, 0, bw, m.titleH()));
        rects.add(new Rect("tabstrip", "tabstrip", 0, m.titleH(), W, m.tabH()));

        // Tab strip: 60 + 7 px per code point, clamped to [120, 220], truncated at W-8.
        int tx = 8;
        for (int i = 0; i < sc.tabs.size(); i++) {
            String label = sc.tabs.get(i);
            int tw = clamp(60 + 7 * label.codePointCount(0, label.length()), 120, 220);
            if (tx + tw > W - 8) tw = Math.max(0, W - 8 - tx);
            int ty = m.titleH();
            rects.add(new Rect("tab." + i, "tab", tx, ty, tw, m.tabH()));
            int cy = ty + Math.floorDiv(m.tabH() - 16, 2);
            rects.add(new Rect("tabclose." + i, "tabclose", tx + tw - 24, cy, 16, 16));
            tx += tw + 2;
        }

        rects.add(new Rect("statusbar", "statusbar", 0, H - m.statusH(), W, m.statusH()));
        int dy = m.titleH() + m.tabH();
        int dh = H - dy - m.statusH();
        rects.add(new Rect("docarea", "docarea", 0, dy, W, dh));

        if (sc.dock != null) walk(sc.dock, new Box(0, dy, W, dh), rects, splits, m, ratios);

        if (sc.menuOpen != 0) {
            int mh = 32, mw = 200;
            rects.add(new Rect("menu", "menu", 8, m.titleH(), mw, mh * sc.menuItems.size()));
            for (int i = 0; i < sc.menuItems.size(); i++) {
                rects.add(new Rect("menu." + i, "menuitem", 8, m.titleH() + i * mh, mw, mh));
            }
        }
        return new Result(rects, splits, m);
    }

    private static void walk(Scene.DockNode node, Box r, List<Rect> rects, List<Split> splits,
                             Metrics m, Map<String, Integer> ratios) {
        if (node.panel) {
            rects.add(new Rect("panel." + node.name, "panel", r.x(), r.y(), r.w(), r.h()));
            rects.add(new Rect("panelheader." + node.name, "panelheader", r.x(), r.y(), r.w(), m.panelH()));
            return;
        }
        boolean horiz = "h".equals(node.axis);
        int avail = (horiz ? r.w() : r.h()) - m.splitW();
        String sid = String.valueOf(splits.size() + 1);
        int ratio = ratios != null && ratios.containsKey(sid) ? ratios.get(sid) : node.ratio;
        int a = Math.floorDiv(avail * ratio + 500, 1000);
        a = clamp(a, Math.min(MIN_CHILD, avail), avail - Math.min(MIN_CHILD, avail));
        Box aBox = horiz ? new Box(r.x(), r.y(), a, r.h()) : new Box(r.x(), r.y(), r.w(), a);
        Box sBox = horiz ? new Box(r.x() + a, r.y(), m.splitW(), r.h())
                         : new Box(r.x(), r.y() + a, r.w(), m.splitW());
        Box bBox = horiz ? new Box(r.x() + a + m.splitW(), r.y(), avail - a, r.h())
                         : new Box(r.x(), r.y() + a + m.splitW(), r.w(), avail - a);
        // Register before walking children so nested splitters get the higher ids.
        splits.add(new Split(sid, node.axis, ratio, r, sBox, avail));
        walk(node.children.get(0), aBox, rects, splits, m, ratios);
        rects.add(new Rect("splitter." + sid, "splitter", sBox.x(), sBox.y(), sBox.w(), sBox.h()));
        walk(node.children.get(1), bBox, rects, splits, m, ratios);
    }

    public static int clamp(int v, int lo, int hi) {
        return v < lo ? lo : (v > hi ? hi : v);
    }
}
