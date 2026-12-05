package bwre

/**
 * Deterministic integer layout (SPEC §4). Split sizes are
 * floor((avail * permille + 500) / 1000), clamped to keep MIN_CHILD on both sides.
 */
object Layout {
    const val MIN_CHILD = 120

    data class Metrics(val titleH: Int, val tabH: Int, val panelH: Int, val statusH: Int,
                       val splitW: Int, val btnW: Int, val radius: Int)

    /** Plain geometry used while walking the dock tree (never emitted). */
    data class Box(val x: Int, val y: Int, val w: Int, val h: Int) {
        fun inside(px: Int, py: Int) = px >= x && py >= y && px < x + w && py < y + h
    }

    /** An emitted rect: "L <id> <role> <x> <y> <w> <h>". */
    data class Rect(val id: String, val role: String, val x: Int, val y: Int, val w: Int, val h: Int) {
        fun inside(px: Int, py: Int) = px >= x && py >= y && px < x + w && py < y + h
    }

    /** A split captured during the walk; rect is the splitter rect, parent the split's rect. */
    data class Split(val id: String, val axis: String, val ratio: Int,
                     val parent: Box, val rect: Box, val avail: Int)

    data class Result(val rects: List<Rect>, val splits: List<Split>, val metrics: Metrics)

    fun metrics(sc: Scene): Metrics = Metrics(
        intToken(sc, "titleH"), intToken(sc, "tabH"), intToken(sc, "panelH"), intToken(sc, "statusH"),
        intToken(sc, "splitW"), intToken(sc, "btnW"), intToken(sc, "radius")
    )

    private fun intToken(sc: Scene, key: String): Int =
        (sc.theme[key] ?: throw IllegalStateException("theme token missing: " + key)).trim().toInt()

    fun clamp(v: Int, lo: Int, hi: Int): Int = if (v < lo) lo else if (v > hi) hi else v

    fun compute(sc: Scene, ratios: Map<String, Int>?): Result {
        val W = sc.w
        val H = sc.h
        val m = metrics(sc)
        val rects = ArrayList<Rect>()
        val splits = ArrayList<Split>()

        rects.add(Rect("frame", "frame", 0, 0, W, H))
        rects.add(Rect("titlebar", "titlebar", 0, 0, W, m.titleH))
        val bw = m.btnW
        rects.add(Rect("button.min", "button", W - 3 * bw, 0, bw, m.titleH))
        rects.add(Rect("button.max", "button", W - 2 * bw, 0, bw, m.titleH))
        rects.add(Rect("button.close", "button", W - bw, 0, bw, m.titleH))
        rects.add(Rect("tabstrip", "tabstrip", 0, m.titleH, W, m.tabH))

        // 60 + 7 px per code point, clamped to [120, 220], truncated at W-8.
        var tx = 8
        for (i in sc.tabs.indices) {
            val label = sc.tabs[i]
            var tw = clamp(60 + 7 * label.codePointCount(0, label.length), 120, 220)
            if (tx + tw > W - 8) tw = maxOf(0, W - 8 - tx)
            val ty = m.titleH
            rects.add(Rect("tab." + i, "tab", tx, ty, tw, m.tabH))
            val cy = ty + Math.floorDiv(m.tabH - 16, 2)
            rects.add(Rect("tabclose." + i, "tabclose", tx + tw - 24, cy, 16, 16))
            tx += tw + 2
        }

        rects.add(Rect("statusbar", "statusbar", 0, H - m.statusH, W, m.statusH))
        val dy = m.titleH + m.tabH
        val dh = H - dy - m.statusH
        rects.add(Rect("docarea", "docarea", 0, dy, W, dh))

        sc.dock?.let { walk(it, Box(0, dy, W, dh), rects, splits, m, ratios) }

        if (sc.menuOpen != 0) {
            val mh = 32
            val mw = 200
            rects.add(Rect("menu", "menu", 8, m.titleH, mw, mh * sc.menuItems.size))
            for (i in sc.menuItems.indices) {
                rects.add(Rect("menu." + i, "menuitem", 8, m.titleH + i * mh, mw, mh))
            }
        }
        return Result(rects, splits, m)
    }

    private fun walk(node: DockNode, r: Box, rects: MutableList<Rect>, splits: MutableList<Split>,
                     m: Metrics, ratios: Map<String, Int>?) {
        if (node is DockNode.Panel) {
            rects.add(Rect("panel." + node.name, "panel", r.x, r.y, r.w, r.h))
            rects.add(Rect("panelheader." + node.name, "panelheader", r.x, r.y, r.w, m.panelH))
            return
        }
        node as DockNode.Split
        val horiz = node.axis == "h"
        val avail = (if (horiz) r.w else r.h) - m.splitW
        val sid = (splits.size + 1).toString()
        val ratio = if (ratios != null && ratios.containsKey(sid)) ratios[sid]!! else node.ratio
        var a = Math.floorDiv(avail * ratio + 500, 1000)
        a = clamp(a, minOf(MIN_CHILD, avail), avail - minOf(MIN_CHILD, avail))
        val aBox = if (horiz) Box(r.x, r.y, a, r.h) else Box(r.x, r.y, r.w, a)
        val sBox = if (horiz) Box(r.x + a, r.y, m.splitW, r.h) else Box(r.x, r.y + a, r.w, m.splitW)
        val bBox = if (horiz) Box(r.x + a + m.splitW, r.y, avail - a, r.h)
        else Box(r.x, r.y + a + m.splitW, r.w, avail - a)
        // Register before walking children so nested splitters get the higher ids.
        splits.add(Split(sid, node.axis, ratio, r, sBox, avail))
        walk(node.children[0], aBox, rects, splits, m, ratios)
        rects.add(Rect("splitter." + sid, "splitter", sBox.x, sBox.y, sBox.w, sBox.h))
        walk(node.children[1], bBox, rects, splits, m, ratios)
    }
}
