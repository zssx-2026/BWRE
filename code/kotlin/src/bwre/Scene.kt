package bwre

/** A dock tree node: a panel leaf or a split with exactly two children. */
sealed class DockNode {
    class Panel(val name: String) : DockNode()
    class Split(val axis: String, val ratio: Int) : DockNode() {
        val children = ArrayList<DockNode>()
    }
}

/** Parsed .scene document: geometry, theme tokens, dock tree, tabs, menu, probe points (SPEC §2, §3). */
class Scene {
    var id = "scene"
    var w = 800
    var h = 600
    var dpi = 1.0
    var state = "normal"
    var active = 1
    var title = "BWRE"
    val theme: MutableMap<String, String> = LinkedHashMap(DEFAULTS)
    var dock: DockNode? = null
    val tabs = ArrayList<String>()
    var activeTab = 0
    var menuOpen = 0
    val menuItems = ArrayList<String>()
    val hits = ArrayList<IntArray>()

    companion object {
        val DEFAULTS: Map<String, String> = linkedMapOf(
            "bg" to "#1b1b1b", "chrome" to "#2b2b2b", "border" to "#0e0e0e", "text" to "#d6d6d6",
            "accent" to "#2d7ff9", "panel" to "#232323", "panelHeader" to "#2f2f2f",
            "tabActive" to "#3a3a3a", "tabIdle" to "#262626", "btnHover" to "#3f3f3f",
            "radius" to "8", "titleH" to "40", "tabH" to "32", "panelH" to "28",
            "statusH" to "24", "splitW" to "6", "btnW" to "46"
        )

        fun parse(text: String): Scene {
            val sc = Scene()
            val stack = ArrayList<DockNode?>()
            for (raw in text.split("\\r?\\n".toRegex())) {
                val line = raw.trim()
                if (line.isEmpty() || line.startsWith("#")) continue
                val t = Tokenizer.tokenize(line)
                if (t.isEmpty()) continue
                when (t[0]) {
                    "scene" -> {
                        sc.id = t[1]
                        sc.w = t[2].toInt()
                        sc.h = t[3].toInt()
                        sc.dpi = t[4].toDouble()
                        sc.state = t[5]
                        sc.active = t[6].toInt()
                        if (t.size > 7) sc.title = t[7]
                    }
                    "theme" -> for (i in 1 until t.size) {
                        val kv = t[i]
                        val p = kv.indexOf('=')
                        if (p > 0) sc.theme[kv.substring(0, p)] = kv.substring(p + 1)
                    }
                    "dock" -> {
                        val depth = t[1].toInt()
                        val node: DockNode = if (t[2] == "panel") DockNode.Panel(t[3])
                        else DockNode.Split(t[2], Engine.permille(t[3]))
                        while (stack.size > depth) stack.removeAt(stack.size - 1)
                        if (depth == 0) {
                            sc.dock = node
                        } else {
                            val parent = if (depth - 1 < stack.size) stack[depth - 1] else null
                            if (parent !is DockNode.Split) throw IllegalStateException("dock: bad parent depth " + depth)
                            parent.children.add(node)
                        }
                        while (stack.size <= depth) stack.add(null)
                        stack[depth] = node
                    }
                    "tabs" -> {
                        sc.tabs.clear()
                        for (i in 2 until t.size) sc.tabs.add(t[i])
                    }
                    "active" -> sc.activeTab = t[1].toInt()
                    "menu" -> {
                        sc.menuOpen = t[1].toInt()
                        sc.menuItems.clear()
                        for (i in 3 until t.size) sc.menuItems.add(t[i])
                    }
                    "hits" -> sc.hits.clear()
                    "hit" -> sc.hits.add(intArrayOf(t[1].toInt(), t[2].toInt()))
                    else -> { /* unknown directives are ignored */ }
                }
            }
            return sc
        }
    }
}
