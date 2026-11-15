package bwre;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Parsed .scene document: geometry, theme tokens, dock tree, tabs, menu, probe points (SPEC §2, §3). */
public final class Scene {
    /** A dock tree node: either a panel leaf or a split with exactly two children. */
    public static final class DockNode {
        public final boolean panel;
        public final String name;
        public final String axis;   // "h" | "v" for splits
        public final int ratio;     // permille
        public final List<DockNode> children = new ArrayList<>();

        private DockNode(boolean panel, String name, String axis, int ratio) {
            this.panel = panel;
            this.name = name;
            this.axis = axis;
            this.ratio = ratio;
        }

        static DockNode panel(String name) { return new DockNode(true, name, null, 0); }
        static DockNode split(String axis, int ratio) { return new DockNode(false, null, axis, ratio); }
    }

    public String id = "scene";
    public int w = 800;
    public int h = 600;
    public double dpi = 1.0;
    public String state = "normal";
    public int active = 1;
    public String title = "BWRE";
    public final Map<String, String> theme = new LinkedHashMap<>();
    public DockNode dock;
    public final List<String> tabs = new ArrayList<>();
    public int activeTab = 0;
    public int menuOpen = 0;
    public final List<String> menuItems = new ArrayList<>();
    public final List<int[]> hits = new ArrayList<>();

    private Scene() { theme.putAll(defaults()); }

    public static Map<String, String> defaults() {
        Map<String, String> d = new LinkedHashMap<>();
        d.put("bg", "#1b1b1b");
        d.put("chrome", "#2b2b2b");
        d.put("border", "#0e0e0e");
        d.put("text", "#d6d6d6");
        d.put("accent", "#2d7ff9");
        d.put("panel", "#232323");
        d.put("panelHeader", "#2f2f2f");
        d.put("tabActive", "#3a3a3a");
        d.put("tabIdle", "#262626");
        d.put("btnHover", "#3f3f3f");
        d.put("radius", "8");
        d.put("titleH", "40");
        d.put("tabH", "32");
        d.put("panelH", "28");
        d.put("statusH", "24");
        d.put("splitW", "6");
        d.put("btnW", "46");
        return d;
    }

    public static Scene parse(String text) {
        Scene sc = new Scene();
        List<DockNode> stack = new ArrayList<>();
        for (String raw : text.split("\r?\n", -1)) {
            String line = raw.strip();
            if (line.isEmpty() || line.startsWith("#")) continue;
            List<String> t = Tokenizer.tokenize(line);
            if (t.isEmpty()) continue;
            switch (t.get(0)) {
                case "scene" -> {
                    sc.id = t.get(1);
                    sc.w = Integer.parseInt(t.get(2));
                    sc.h = Integer.parseInt(t.get(3));
                    sc.dpi = Double.parseDouble(t.get(4));
                    sc.state = t.get(5);
                    sc.active = Integer.parseInt(t.get(6));
                    if (t.size() > 7) sc.title = t.get(7);
                }
                case "theme" -> {
                    for (int i = 1; i < t.size(); i++) {
                        String kv = t.get(i);
                        int p = kv.indexOf('=');
                        if (p > 0) sc.theme.put(kv.substring(0, p), kv.substring(p + 1));
                    }
                }
                case "dock" -> {
                    int depth = Integer.parseInt(t.get(1));
                    DockNode node = t.get(2).equals("panel")
                            ? DockNode.panel(t.get(3))
                            : DockNode.split(t.get(2), Engine.permille(t.get(3)));
                    // Depth-first tree: the stack holds the node at every open depth.
                    while (stack.size() > depth) stack.remove(stack.size() - 1);
                    if (depth == 0) {
                        sc.dock = node;
                    } else {
                        DockNode parent = depth - 1 < stack.size() ? stack.get(depth - 1) : null;
                        if (parent == null || parent.panel) throw new IllegalStateException("dock: bad parent depth " + depth);
                        parent.children.add(node);
                    }
                    while (stack.size() <= depth) stack.add(null);
                    stack.set(depth, node);
                }
                case "tabs" -> {
                    sc.tabs.clear();
                    for (int i = 2; i < t.size(); i++) sc.tabs.add(t.get(i));
                }
                case "active" -> sc.activeTab = Integer.parseInt(t.get(1));
                case "menu" -> {
                    sc.menuOpen = Integer.parseInt(t.get(1));
                    sc.menuItems.clear();
                    for (int i = 3; i < t.size(); i++) sc.menuItems.add(t.get(i));
                }
                case "hits" -> sc.hits.clear();
                case "hit" -> sc.hits.add(new int[]{Integer.parseInt(t.get(1)), Integer.parseInt(t.get(2))});
                default -> { /* unknown directives are ignored, like the reference */ }
            }
        }
        return sc;
    }
}
