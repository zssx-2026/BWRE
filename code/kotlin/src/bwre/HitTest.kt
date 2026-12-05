package bwre

/** Hit-test in the normative priority order (SPEC §5). Rects are half-open. */
object HitTest {
    const val RESIZE = 6

    fun hit(sc: Scene, layout: Layout.Result, x: Int, y: Int, state: String, menuOpen: Int): String {
        if (menuOpen != 0) {
            val menu = find(layout, "menu")
            if (menu != null && menu.inside(x, y)) {
                for (i in sc.menuItems.indices) {
                    val it = find(layout, "menu." + i)
                    if (it != null && it.inside(x, y)) return "menu." + i
                }
                return "menu"
            }
        }
        if (state == "normal") {
            val e = RESIZE
            if (x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
                val l = x < e
                val r = x >= sc.w - e
                val t = y < e
                val b = y >= sc.h - e
                if (t && l) return "resize.nw"
                if (t && r) return "resize.ne"
                if (b && l) return "resize.sw"
                if (b && r) return "resize.se"
                if (t) return "resize.n"
                if (b) return "resize.s"
                if (l) return "resize.w"
                if (r) return "resize.e"
            }
        }
        for (id in arrayOf("button.close", "button.max", "button.min")) {
            val r = find(layout, id)
            if (r != null && r.inside(x, y)) return id
        }
        for (i in sc.tabs.indices) {
            val c = find(layout, "tabclose." + i)
            if (c != null && c.inside(x, y)) return "tabclose." + i
            val t = find(layout, "tab." + i)
            if (t != null && t.inside(x, y)) return "tab." + i
        }
        for (s in layout.splits) if (s.rect.inside(x, y)) return "splitter." + s.id
        for (r in layout.rects) {
            if (r.role == "panelheader" && r.inside(x, y)) return "panelheader." + r.id.substring(12)
        }
        val ts = find(layout, "tabstrip")
        if (ts != null && ts.inside(x, y)) return "tabstrip"
        val tb = find(layout, "titlebar")
        if (tb != null && tb.inside(x, y)) return "caption"
        val sb = find(layout, "statusbar")
        if (sb != null && sb.inside(x, y)) return "statusbar"
        if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return "client"
        return "outside"
    }

    private fun find(layout: Layout.Result, id: String): Layout.Rect? =
        layout.rects.firstOrNull { it.id == id }
}
