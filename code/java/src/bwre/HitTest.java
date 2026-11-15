package bwre;

import bwre.Layout.Box;
import bwre.Layout.Rect;
import bwre.Layout.Result;

/** Hit-test in the normative priority order (SPEC §5). Rects are half-open. */
public final class HitTest {
    public static final int RESIZE = 6;

    private HitTest() {}

    public static String hit(Scene sc, Result layout, int x, int y, String state, int menuOpen) {
        if (menuOpen != 0) {
            Rect menu = find(layout, "menu");
            if (menu != null && menu.inside(x, y)) {
                for (int i = 0; i < sc.menuItems.size(); i++) {
                    Rect it = find(layout, "menu." + i);
                    if (it != null && it.inside(x, y)) return "menu." + i;
                }
                return "menu";
            }
        }
        if ("normal".equals(state)) {
            int e = RESIZE;
            if (x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
                boolean l = x < e, r = x >= sc.w - e, t = y < e, b = y >= sc.h - e;
                if (t && l) return "resize.nw";
                if (t && r) return "resize.ne";
                if (b && l) return "resize.sw";
                if (b && r) return "resize.se";
                if (t) return "resize.n";
                if (b) return "resize.s";
                if (l) return "resize.w";
                if (r) return "resize.e";
            }
        }
        for (String id : new String[]{"button.close", "button.max", "button.min"}) {
            Rect r = find(layout, id);
            if (r != null && r.inside(x, y)) return id;
        }
        for (int i = 0; i < sc.tabs.size(); i++) {
            Rect c = find(layout, "tabclose." + i);
            if (c != null && c.inside(x, y)) return "tabclose." + i;
            Rect t = find(layout, "tab." + i);
            if (t != null && t.inside(x, y)) return "tab." + i;
        }
        for (Layout.Split s : layout.splits()) {
            if (s.rect().inside(x, y)) return "splitter." + s.id();
        }
        for (Rect r : layout.rects()) {
            if ("panelheader".equals(r.role()) && r.inside(x, y)) return "panelheader." + r.id().substring(12);
        }
        Rect ts = find(layout, "tabstrip");
        if (ts != null && ts.inside(x, y)) return "tabstrip";
        Rect tb = find(layout, "titlebar");
        if (tb != null && tb.inside(x, y)) return "caption";
        Rect sb = find(layout, "statusbar");
        if (sb != null && sb.inside(x, y)) return "statusbar";
        if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return "client";
        return "outside";
    }

    private static Rect find(Result layout, String id) {
        for (Rect r : layout.rects()) if (id.equals(r.id())) return r;
        return null;
    }
}
