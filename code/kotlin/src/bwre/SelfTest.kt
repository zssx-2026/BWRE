package bwre

/** Minimal in-process checks: permille parsing, split math, one hit token, S line shape. */
object SelfTest {
    fun run(sc: Scene): Int {
        var n = 0
        check(Engine.permille("0.72") == 720, "permille 0.72")
        n++
        check(Engine.permille("1") == 1000, "permille 1")
        n++
        check(Engine.permille(".5") == 500, "permille .5")
        n++
        check(Engine.permille("-0.125") == -125, "permille -0.125")
        n++

        val lay = Layout.compute(sc, null)
        val doc = lay.rects.first { it.id == "docarea" }
        check(doc.x == 0 && doc.y == 72 && doc.w == 1280 && doc.h == 704, "docarea rect")
        n++
        check(lay.splits.size == 2, "two splitters")
        n++
        check(lay.splits[0].id == "1" && lay.splits[0].avail == 1274, "splitter 1 avail")
        n++
        check(lay.splits[0].parent.x == 0, "splitter parent origin")
        n++
        check(HitTest.hit(sc, lay, 4, 4, sc.state, sc.menuOpen) == "resize.nw", "corner hit")
        n++
        check(HitTest.hit(sc, lay, 640, 20, sc.state, sc.menuOpen) == "caption", "caption hit")
        n++
        check(HitTest.hit(sc, lay, 1210, 20, sc.state, sc.menuOpen) == "button.close", "close hit")
        n++

        val res = Engine.run(sc, emptyList())
        check(res.state == "normal" && res.activeTab == 0, "initial state")
        n++
        check(res.lines.last().startsWith("S active=1 state=normal tab=0 menu=0 ratios=1:"), "S line prefix")
        n++
        return n
    }
}
