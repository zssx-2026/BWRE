package bwre

import java.util.LinkedHashMap

/**
 * BWRE/1 interaction state machine and canonical output (SPEC §6, §8).
 * Pure: no window system involved, so a GUI front end can drive the same logic.
 */
object Engine {
    const val SPEC = "BWRE/1"

    data class Event(val type: String, val a: String?, val b: String?, val c: String?)

    data class Result(
        val lines: List<String>, val active: Boolean, val state: String, val activeTab: Int,
        val menu: Int, val ratios: Map<String, Int>, val ops: List<String>
    )

    private class Drag(val mode: String, val edge: String?, x: Int, y: Int) {
        var lastX = x
        var lastY = y
        var snapped = false
    }

    /** Decimal string to integer permille (720 = 0.72); never uses float rounding. */
    fun permille(raw: String): Int {
        var s = raw.trim()
        var neg = false
        if (s.startsWith("-")) { neg = true; s = s.substring(1) }
        val dot = s.indexOf('.')
        var ip = if (dot < 0) s else s.substring(0, dot)
        var fp = if (dot < 0) "" else s.substring(dot + 1)
        if (ip.isEmpty()) ip = "0"
        while (fp.length < 3) fp += "0"
        fp = fp.substring(0, 3)
        val v = ip.toInt() * 1000 + fp.toInt()
        return if (neg) -v else v
    }

    fun parseEvents(text: String): List<Event> {
        val ev = ArrayList<Event>()
        for (raw in text.split(Regex("\\r?\\n"))) {
            val line = raw.trim()
            if (line.isEmpty() || line.startsWith("#")) continue
            val t = Tokenizer.tokenize(line)
            if (t.isEmpty()) continue
            ev.add(Event(t[0], at(t, 1), at(t, 2), at(t, 3)))
        }
        return ev
    }

    private fun at(t: List<String>, i: Int): String? = if (i < t.size) t[i] else null

    private fun intOr(s: String?): Int {
        if (s == null) return 0
        return try { s.trim().toInt() } catch (ex: NumberFormatException) { 0 }
    }

    fun run(sc: Scene, events: List<Event>): Result {
        val initial = Layout.compute(sc, null)

        // H lines are always taken against the initial layout and the scene's own state.
        val hitLines = ArrayList<String>()
        for (h in sc.hits) {
            hitLines.add("H " + h[0] + " " + h[1] + " " + HitTest.hit(sc, initial, h[0], h[1], sc.state, sc.menuOpen))
        }

        var active = sc.active != 0
        var state = sc.state
        var activeTab = sc.activeTab
        var menu = sc.menuOpen
        val ratios = LinkedHashMap<String, Int>()
        for (s in initial.splits) ratios[s.id] = s.ratio

        val ops = ArrayList<String>()
        var drag: Drag? = null
        var hover: String? = null
        val W = sc.w

        for (e in events) {
            val x = intOr(e.a)
            val y = intOr(e.b)
            when (e.type) {
                "down" -> {
                    var tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                    if (!active) { active = true; ops.add("activate") }
                    if (menu != 0 && !tok.startsWith("menu")) {
                        menu = 0
                        ops.add("menu.close")
                        tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                    }
                    when {
                        tok == "caption" || tok == "tabstrip" -> {
                            drag = Drag("move", null, x, y)
                            ops.add("drag.start move")
                        }
                        tok.startsWith("resize.") -> {
                            drag = Drag("resize", tok.substring(7), x, y)
                            ops.add("resize.start " + drag!!.edge)
                        }
                        tok == "button.min" -> { state = "minimized"; ops.add("minimize") }
                        tok == "button.max" -> {
                            if (state == "maximized") { state = "normal"; ops.add("restore") }
                            else { state = "maximized"; ops.add("maximize") }
                        }
                        tok == "button.close" -> ops.add("close")
                        tok.startsWith("tabclose.") -> {
                            val i = intOr(tok.substring(9))
                            ops.add("close-tab " + i)
                            if (i >= 0 && i < sc.tabs.size) sc.tabs.removeAt(i)
                            activeTab = Layout.clamp(activeTab, 0, maxOf(0, sc.tabs.size - 1))
                            if (sc.tabs.isEmpty()) ops.add("close")
                        }
                        tok.startsWith("tab.") -> {
                            activeTab = intOr(tok.substring(4))
                            ops.add("activate-tab " + activeTab)
                        }
                        tok.startsWith("splitter.") -> {
                            val sid = tok.substring(9)
                            drag = Drag("splitter", sid, x, y)
                            ops.add("splitter.start " + sid)
                        }
                        tok.startsWith("panelheader.") -> ops.add("panel.drag " + tok.substring(12))
                        tok.startsWith("menu.") -> { ops.add("menu.command " + tok.substring(5)); menu = 0 }
                    }
                }
                "move" -> {
                    val d = drag
                    if (d != null && d.mode == "move") {
                        val dx = x - d.lastX
                        val dy = y - d.lastY
                        d.lastX = x
                        d.lastY = y
                        ops.add("window.move " + dx + " " + dy)
                        if (!d.snapped) {
                            // Snap latch: only the first matching edge per drag fires.
                            if (y <= 6) { ops.add("snap.top"); d.snapped = true }
                            else if (x <= 6) { ops.add("snap.left"); d.snapped = true }
                            else if (x >= W - 6) { ops.add("snap.right"); d.snapped = true }
                        }
                    } else if (d != null && d.mode == "resize") {
                        val dx = x - d.lastX
                        val dy = y - d.lastY
                        d.lastX = x
                        d.lastY = y
                        ops.add("resize " + d.edge + " " + dx + " " + dy)
                    } else if (d != null && d.mode == "splitter") {
                        var sp: Layout.Split? = null
                        for (s in Layout.compute(sc, ratios).splits) if (s.id == d.edge) sp = s
                        if (sp != null) {
                            // The reference measures from the split's PARENT origin, not the splitter
                            // rect; the golden files encode that, so a port must match it.
                            val pos = if (sp.axis == "h") x - sp.parent.x else y - sp.parent.y
                            val ratio = Layout.clamp(
                                Math.floorDiv(1000 * pos + Math.floorDiv(sp.avail, 2), sp.avail), 200, 800)
                            ratios[d.edge!!] = ratio
                            ops.add("splitter " + d.edge + " " + ratio)
                        }
                    } else {
                        val tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                        if (tok != hover) { hover = tok; ops.add("hover " + tok) }
                    }
                }
                "up" -> {
                    if (drag != null) {
                        ops.add((if (drag!!.mode == "move") "drag" else drag!!.mode) + ".end")
                        drag = null
                    }
                }
                "dbl" -> {
                    val tok = HitTest.hit(sc, Layout.compute(sc, ratios), x, y, state, menu)
                    if (tok == "caption" || tok == "tabstrip") {
                        if (state == "maximized") { state = "normal"; ops.add("restore") }
                        else { state = "maximized"; ops.add("maximize") }
                    }
                }
                "key" -> {
                    if ("Escape" == e.a && menu != 0) { menu = 0; ops.add("menu.close") }
                    else if ("F11" == e.a) {
                        if (state == "maximized") { state = "normal"; ops.add("restore") }
                        else { state = "maximized"; ops.add("maximize") }
                    }
                }
                else -> { /* unknown events are ignored */ }
            }
        }

        val last = Layout.compute(sc, ratios)
        val lines = ArrayList<String>()
        for (r in last.rects) lines.add("L " + r.id + " " + r.role + " " + r.x + " " + r.y + " " + r.w + " " + r.h)
        lines.addAll(hitLines)
        for (o in ops) lines.add("O " + o)
        val rat = StringBuilder()
        for (s in last.splits) {
            if (rat.isNotEmpty()) rat.append(';')
            rat.append(s.id).append(':').append(ratios[s.id])
        }
        if (rat.isEmpty()) rat.append('-')
        lines.add("S active=" + (if (active) 1 else 0) + " state=" + state + " tab=" + activeTab +
            " menu=" + menu + " ratios=" + rat)
        return Result(lines, active, state, activeTab, menu, ratios, ops)
    }

    fun canonical(sc: Scene, events: List<Event>, lang: String): String {
        val res = run(sc, events)
        val sb = StringBuilder()
        sb.append(SPEC).append(' ').append(lang).append('\n')
        for (l in res.lines) sb.append(l).append('\n')
        sb.append("END\n")
        return sb.toString()
    }
}
