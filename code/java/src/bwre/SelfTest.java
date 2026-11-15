package bwre;

import java.util.List;

/** --self-test: internal assertions, no window and no golden files. */
public final class SelfTest {
    private static int checks = 0;

    private SelfTest() {}

    private static void check(boolean ok, String what) {
        checks++;
        if (!ok) throw new IllegalStateException("self-test failed: " + what);
    }

    public static int run(Scene sc, List<Engine.Event> events) {
        checks = 0;
        check(Engine.permille("0.72") == 720, "permille 0.72");
        check(Engine.permille("0.5") == 500, "permille 0.5");
        check(Engine.permille("1") == 1000, "permille 1");
        check(Engine.permille("0.1234") == 123, "permille 0.1234 truncates");
        check(Engine.permille(".5") == 500, "permille .5");
        check(Engine.permille("-0.25") == -250, "permille -0.25");

        Layout.Result L = Layout.compute(sc, null);
        check(rect(L, "docarea").equals("0 72 1280 704"), "docarea");
        check(rect(L, "panel.documents").equals("0 72 917 704"), "panel.documents");
        check(rect(L, "splitter.1").equals("917 72 6 704"), "splitter.1");
        check(rect(L, "panel.layers").equals("923 72 357 405"), "panel.layers");
        check(rect(L, "tab.0").equals("8 40 165 32"), "tab.0");
        check(rect(L, "tabclose.1").equals("330 48 16 16"), "tabclose.1");

        check(HitTest.hit(sc, L, 4, 4, "normal", 0).equals("resize.nw"), "hit nw");
        check(HitTest.hit(sc, L, 640, 20, "normal", 0).equals("caption"), "hit caption");
        check(HitTest.hit(sc, L, 1210, 20, "normal", 0).equals("button.max"), "hit button.max");
        check(HitTest.hit(sc, L, 1276, 800, "normal", 0).equals("outside"), "hit outside");
        check(HitTest.hit(sc, L, 500, 40, "normal", 0).equals("tabstrip"), "hit tabstrip");

        String out = Engine.canonical(sc, events, "java");
        check(out.startsWith("BWRE/1 java\n"), "first line");
        check(out.endsWith("END\n"), "END last line");
        Engine.Result res = Engine.run(sc, events);
        check(res.lines().get(res.lines().size() - 1).equals(
                "S active=1 state=normal tab=0 menu=0 ratios=1:720;2:580"), "S line");
        return checks;
    }

    private static String rect(Layout.Result L, String id) {
        for (Layout.Rect r : L.rects()) {
            if (r.id().equals(id)) return r.x() + " " + r.y() + " " + r.w() + " " + r.h();
        }
        return "<missing>";
    }
}
