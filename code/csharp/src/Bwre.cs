// Bwre.cs — BWRE/1 engine for C# (.NET Framework 4.0, C# 5).
// Library API: parse scene -> integer layout -> hit-test -> interaction -> canonical text.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace Bwre
{
    public class Rect
    {
        public string Id;
        public string Role;
        public int X, Y, W, H;

        public Rect() { Id = ""; Role = ""; }

        public Rect(string id, string role, int x, int y, int w, int h)
        {
            Id = id; Role = role; X = x; Y = y; W = w; H = h;
        }

        public bool Contains(int x, int y)
        {
            return x >= X && y >= Y && x < X + W && y < Y + H;
        }
    }

    // One split node's runtime record: split box, splitter box, available axis size.
    public class Split
    {
        public string Id;
        public char Axis;
        public int Ratio;
        public Rect Box;
        public Rect SRect;
        public int Avail;
    }

    // Dock tree node: Kind 0 = panel leaf, 1 = split with two children.
    public class Node
    {
        public int Kind;
        public string Name = "";
        public char Axis = 'h';
        public int Ratio;
        public int[] Child = new int[2] { -1, -1 };
        public int NChild;
    }

    public class Scene
    {
        public string Id = "scene";
        public int W = 800, H = 600;
        public string Dpi = "1";
        public string State = "normal";
        public int Active = 1;
        public string Title = "BWRE";

        // theme: the six numeric metrics drive layout, colours are for painting
        public int TitleH = 40, TabH = 32, PanelH = 28, StatusH = 24, SplitW = 6, BtnW = 46, Radius = 8;
        public string Bg = "#1b1b1b", Chrome = "#2b2b2b", Border = "#0e0e0e", Text = "#d6d6d6";
        public string Accent = "#2d7ff9", Panel = "#232323", PanelHeader = "#2f2f2f";
        public string TabActive = "#3a3a3a", TabIdle = "#262626", BtnHover = "#3f3f3f";

        public List<Node> Nodes = new List<Node>();
        public int Root = -1;

        public List<string> Tabs = new List<string>();
        public int ActiveTab;

        public int MenuOpen;
        public List<string> MenuItems = new List<string>();

        public List<int[]> Hits = new List<int[]>();

        public Scene Clone()
        {
            Scene c = (Scene)MemberwiseClone();
            c.Nodes = new List<Node>(Nodes);
            c.Tabs = new List<string>(Tabs);
            c.MenuItems = new List<string>(MenuItems);
            c.Hits = new List<int[]>(Hits);
            return c;
        }
    }

    public class Event
    {
        public string Type = "";
        public string A = "", B = "", C = "";
    }

    public class Layout
    {
        public List<Rect> Rects = new List<Rect>();
        public List<Split> Splits = new List<Split>();
    }

    public class RunResult
    {
        public Layout Layout = new Layout();      // final layout, after all events
        public List<string> Hits = new List<string>();  // tokens against the initial layout
        public List<string> Ops = new List<string>();   // operations in event order
        public int Active = 1;
        public string State = "normal";
        public int ActiveTab;
        public int Menu;
        public int[] Ratios = new int[64];        // by splitter number, -1 when absent
    }

    public static class Engine
    {
        public const string Spec = "BWRE/1";
        public const int MinChild = 120;
        public const int Resize = 6;

        private const int DragNone = 0, DragMove = 1, DragResize = 2, DragSplitter = 3;

        public static int FDiv(int a, int b)   // floor(a/b), b > 0
        {
            int q = a / b;
            if ((a % b) != 0 && ((a < 0) != (b < 0))) q--;
            return q;
        }

        public static int Clamp(int v, int lo, int hi)
        {
            return v < lo ? lo : (v > hi ? hi : v);
        }

        private static int ToInt(string s)
        {
            int v;
            if (string.IsNullOrEmpty(s)) return 0;
            if (int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out v)) return v;
            return 0;
        }

        // "0.72" -> 720 by decimal-string parsing, never by float rounding.
        public static int Permille(string src)
        {
            string s = (src ?? "").Trim();
            bool neg = false;
            int i = 0;
            if (i < s.Length && s[i] == '-') { neg = true; i++; }
            long ip = 0;
            while (i < s.Length && s[i] >= '0' && s[i] <= '9') { ip = ip * 10 + (s[i] - '0'); i++; }
            long fp = 0;
            if (i < s.Length && s[i] == '.')
            {
                i++;
                char[] buf = new char[3];
                for (int k = 0; k < 3; k++) buf[k] = i < s.Length ? s[i++] : '0';
                for (int k = 0; k < 3; k++)
                {
                    if (buf[k] < '0' || buf[k] > '9') break;
                    fp = fp * 10 + (buf[k] - '0');
                }
            }
            long v = ip * 1000 + fp;
            return (int)(neg ? -v : v);
        }

        // Whitespace separated tokens; "..." groups a token and \" is a literal quote.
        public static List<string> Tokenize(string line)
        {
            List<string> outp = new List<string>();
            int i = 0;
            while (i < line.Length)
            {
                while (i < line.Length && char.IsWhiteSpace(line[i])) i++;
                if (i >= line.Length) break;
                StringBuilder s = new StringBuilder();
                if (line[i] == '"')
                {
                    i++;
                    while (i < line.Length && line[i] != '"')
                    {
                        if (line[i] == '\\' && i + 1 < line.Length) i++;
                        s.Append(line[i]);
                        i++;
                    }
                    if (i < line.Length) i++;
                }
                else
                {
                    while (i < line.Length && !char.IsWhiteSpace(line[i])) { s.Append(line[i]); i++; }
                }
                outp.Add(s.ToString());
            }
            return outp;
        }

        private static string[] Lines(string text)
        {
            return text.Replace("\r\n", "\n").Split('\n');
        }

        public static Scene ParseScene(string text)
        {
            Scene sc = new Scene();
            List<int> stack = new List<int>();
            foreach (string raw in Lines(text))
            {
                string line = raw.Trim();
                if (line.Length == 0 || line[0] == '#') continue;
                List<string> t = Tokenize(line);
                if (t.Count == 0) continue;
                string k = t[0];
                if (k == "scene")
                {
                    sc.Id = At(t, 1);
                    sc.W = ToInt(At(t, 2));
                    sc.H = ToInt(At(t, 3));
                    sc.Dpi = At(t, 4);
                    sc.State = At(t, 5);
                    sc.Active = ToInt(At(t, 6));
                    sc.Title = At(t, 7).Length == 0 ? "BWRE" : At(t, 7);
                }
                else if (k == "theme")
                {
                    for (int i = 1; i < t.Count; i++)
                    {
                        int eq = t[i].IndexOf('=');
                        if (eq <= 0) continue;
                        string key = t[i].Substring(0, eq);
                        string val = t[i].Substring(eq + 1);
                        int iv = ToInt(val);
                        switch (key)
                        {
                            case "bg": sc.Bg = val; break;
                            case "chrome": sc.Chrome = val; break;
                            case "border": sc.Border = val; break;
                            case "text": sc.Text = val; break;
                            case "accent": sc.Accent = val; break;
                            case "panel": sc.Panel = val; break;
                            case "panelHeader": sc.PanelHeader = val; break;
                            case "tabActive": sc.TabActive = val; break;
                            case "tabIdle": sc.TabIdle = val; break;
                            case "btnHover": sc.BtnHover = val; break;
                            case "radius": sc.Radius = iv; break;
                            case "titleH": sc.TitleH = iv; break;
                            case "tabH": sc.TabH = iv; break;
                            case "panelH": sc.PanelH = iv; break;
                            case "statusH": sc.StatusH = iv; break;
                            case "splitW": sc.SplitW = iv; break;
                            case "btnW": sc.BtnW = iv; break;
                            // unknown keys are ignored
                        }
                    }
                }
                else if (k == "dock")
                {
                    int depth = ToInt(At(t, 1));
                    Node nd = new Node();
                    if (At(t, 2) == "panel")
                    {
                        nd.Kind = 0;
                        nd.Name = At(t, 3);
                    }
                    else
                    {
                        nd.Kind = 1;
                        nd.Axis = At(t, 2).Length > 0 ? At(t, 2)[0] : 'h';
                        nd.Ratio = Permille(At(t, 3));
                    }
                    sc.Nodes.Add(nd);
                    int idx = sc.Nodes.Count - 1;
                    while (stack.Count > depth) stack.RemoveAt(stack.Count - 1);
                    if (depth == 0)
                    {
                        sc.Root = idx;
                    }
                    else
                    {
                        if (stack.Count < depth) return sc;   // malformed tree
                        int par = stack[depth - 1];
                        if (sc.Nodes[par].Kind != 1 || sc.Nodes[par].NChild >= 2) return sc;
                        sc.Nodes[par].Child[sc.Nodes[par].NChild++] = idx;
                    }
                    while (stack.Count <= depth) stack.Add(-1);
                    stack[depth] = idx;
                }
                else if (k == "tabs")
                {
                    sc.Tabs.Clear();
                    for (int i = 2; i < t.Count; i++) sc.Tabs.Add(t[i]);
                }
                else if (k == "active")
                {
                    sc.ActiveTab = ToInt(At(t, 1));
                }
                else if (k == "menu")
                {
                    sc.MenuOpen = ToInt(At(t, 1));
                    sc.MenuItems.Clear();
                    for (int i = 3; i < t.Count; i++) sc.MenuItems.Add(t[i]);
                }
                else if (k == "hits")
                {
                    sc.Hits.Clear();
                }
                else if (k == "hit")
                {
                    sc.Hits.Add(new int[2] { ToInt(At(t, 1)), ToInt(At(t, 2)) });
                }
            }
            return sc;
        }

        private static string At(List<string> t, int i)
        {
            return i >= 0 && i < t.Count ? t[i] : "";
        }

        public static List<Event> ParseEvents(string text)
        {
            List<Event> outp = new List<Event>();
            foreach (string raw in Lines(text))
            {
                string line = raw.Trim();
                if (line.Length == 0 || line[0] == '#') continue;
                List<string> t = Tokenize(line);
                if (t.Count == 0) continue;
                Event e = new Event();
                e.Type = t[0];
                e.A = At(t, 1);
                e.B = At(t, 2);
                e.C = At(t, 3);
                outp.Add(e);
            }
            return outp;
        }

        private static void Push(Layout L, string id, string role, int x, int y, int w, int h)
        {
            L.Rects.Add(new Rect(id, role, x, y, w, h));
        }

        // ratios may be null; otherwise ratios[k] overrides splitter k's ratio.
        public static Layout Build(Scene sc, int[] ratios)
        {
            Layout L = new Layout();
            int W = sc.W, H = sc.H, bw = sc.BtnW;
            Push(L, "frame", "frame", 0, 0, W, H);
            Push(L, "titlebar", "titlebar", 0, 0, W, sc.TitleH);
            Push(L, "button.min", "button", W - 3 * bw, 0, bw, sc.TitleH);
            Push(L, "button.max", "button", W - 2 * bw, 0, bw, sc.TitleH);
            Push(L, "button.close", "button", W - bw, 0, bw, sc.TitleH);
            Push(L, "tabstrip", "tabstrip", 0, sc.TitleH, W, sc.TabH);

            int tx = 8;
            for (int i = 0; i < sc.Tabs.Count; i++)
            {
                // JS string length == UTF-16 code units, which is exactly C# string.Length
                int tw = Clamp(60 + 7 * sc.Tabs[i].Length, 120, 220);
                if (tx + tw > W - 8) tw = Math.Max(0, W - 8 - tx);
                Push(L, "tab." + i, "tab", tx, sc.TitleH, tw, sc.TabH);
                Push(L, "tabclose." + i, "tabclose", tx + tw - 24, sc.TitleH + FDiv(sc.TabH - 16, 2), 16, 16);
                tx += tw + 2;
            }

            Push(L, "statusbar", "statusbar", 0, H - sc.StatusH, W, sc.StatusH);
            int dy = sc.TitleH + sc.TabH;
            int dh = H - dy - sc.StatusH;
            Push(L, "docarea", "docarea", 0, dy, W, dh);

            if (sc.Root >= 0) Walk(L, sc, sc.Root, new Rect("", "", 0, dy, W, dh), ratios);

            if (sc.MenuOpen != 0)
            {
                Push(L, "menu", "menu", 8, sc.TitleH, 200, 32 * sc.MenuItems.Count);
                for (int i = 0; i < sc.MenuItems.Count; i++)
                    Push(L, "menu." + i, "menuitem", 8, sc.TitleH + i * 32, 200, 32);
            }
            return L;
        }

        private static void Walk(Layout L, Scene sc, int idx, Rect rect, int[] ratios)
        {
            Node nd = sc.Nodes[idx];
            if (nd.Kind == 0)
            {
                Push(L, "panel." + nd.Name, "panel", rect.X, rect.Y, rect.W, rect.H);
                Push(L, "panelheader." + nd.Name, "panelheader", rect.X, rect.Y, rect.W, sc.PanelH);
                return;
            }
            bool horiz = nd.Axis == 'h';
            int avail = (horiz ? rect.W : rect.H) - sc.SplitW;
            int sid = L.Splits.Count + 1;
            int ratio = nd.Ratio;
            if (ratios != null && sid < ratios.Length && ratios[sid] >= 0) ratio = ratios[sid];
            int a = FDiv(avail * ratio + 500, 1000);
            int minc = Math.Min(MinChild, avail);
            a = Clamp(a, minc, avail - minc);

            Rect aRect, sRect, bRect;
            if (horiz)
            {
                aRect = new Rect("", "", rect.X, rect.Y, a, rect.H);
                sRect = new Rect("", "", rect.X + a, rect.Y, sc.SplitW, rect.H);
                bRect = new Rect("", "", rect.X + a + sc.SplitW, rect.Y, avail - a, rect.H);
            }
            else
            {
                aRect = new Rect("", "", rect.X, rect.Y, rect.W, a);
                sRect = new Rect("", "", rect.X, rect.Y + a, rect.W, sc.SplitW);
                bRect = new Rect("", "", rect.X, rect.Y + a + sc.SplitW, rect.W, avail - a);
            }
            Split sp = new Split();
            sp.Id = sid.ToString(CultureInfo.InvariantCulture);
            sp.Axis = nd.Axis;
            sp.Ratio = ratio;
            sp.Box = rect;
            sp.SRect = sRect;
            sp.Avail = avail;
            L.Splits.Add(sp);

            Walk(L, sc, nd.Child[0], aRect, ratios);
            Push(L, "splitter." + sp.Id, "splitter", sRect.X, sRect.Y, sRect.W, sRect.H);
            Walk(L, sc, nd.Child[1], bRect, ratios);
        }

        private static Rect Find(Layout L, string id)
        {
            for (int i = 0; i < L.Rects.Count; i++)
                if (L.Rects[i].Id == id) return L.Rects[i];
            return null;
        }

        private static Split FindSplit(Layout L, string id)
        {
            for (int i = 0; i < L.Splits.Count; i++)
                if (L.Splits[i].Id == id) return L.Splits[i];
            return null;
        }

        // Hit-test priority: menu, resize border, buttons, tabs, splitters,
        // panel headers, tab strip, caption, status bar, client, outside.
        public static string HitTest(Scene sc, Layout L, int x, int y, string state, int menuOpen)
        {
            if (menuOpen != 0)
            {
                Rect menu = Find(L, "menu");
                if (menu != null && menu.Contains(x, y))
                {
                    for (int i = 0; i < sc.MenuItems.Count; i++)
                    {
                        string id = "menu." + i;
                        Rect it = Find(L, id);
                        if (it != null && it.Contains(x, y)) return id;
                    }
                    return "menu";
                }
            }
            if (state == "normal" && x >= 0 && x < sc.W && y >= 0 && y < sc.H)
            {
                int e = Resize;
                bool l = x < e, r = x >= sc.W - e, t = y < e, b = y >= sc.H - e;
                if (t && l) return "resize.nw";
                if (t && r) return "resize.ne";
                if (b && l) return "resize.sw";
                if (b && r) return "resize.se";
                if (t) return "resize.n";
                if (b) return "resize.s";
                if (l) return "resize.w";
                if (r) return "resize.e";
            }
            string[] buttons = new string[] { "button.close", "button.max", "button.min" };
            for (int i = 0; i < buttons.Length; i++)
            {
                Rect r = Find(L, buttons[i]);
                if (r != null && r.Contains(x, y)) return buttons[i];
            }
            for (int i = 0; i < sc.Tabs.Count; i++)
            {
                Rect c = Find(L, "tabclose." + i);
                if (c != null && c.Contains(x, y)) return "tabclose." + i;
                Rect t = Find(L, "tab." + i);
                if (t != null && t.Contains(x, y)) return "tab." + i;
            }
            for (int i = 0; i < L.Splits.Count; i++)
                if (L.Splits[i].SRect.Contains(x, y)) return "splitter." + L.Splits[i].Id;
            for (int i = 0; i < L.Rects.Count; i++)
                if (L.Rects[i].Role == "panelheader" && L.Rects[i].Contains(x, y)) return L.Rects[i].Id;
            Rect ts = Find(L, "tabstrip");
            if (ts != null && ts.Contains(x, y)) return "tabstrip";
            Rect tb = Find(L, "titlebar");
            if (tb != null && tb.Contains(x, y)) return "caption";
            Rect sb = Find(L, "statusbar");
            if (sb != null && sb.Contains(x, y)) return "statusbar";
            if (x >= 0 && y >= 0 && x < sc.W && y < sc.H) return "client";
            return "outside";
        }

        private class Drag
        {
            public int Mode;
            public string Edge = "";
            public string Sid = "";
            public int LastX, LastY;
            public bool Snapped;   // snap latch: one snap op per move drag
        }

        public static RunResult Run(Scene sc0, List<Event> events)
        {
            Scene sc = sc0.Clone();   // tab close mutates the scene, like the reference
            RunResult r = new RunResult();
            Drag drag = new Drag();
            string hover = null;
            for (int i = 0; i < r.Ratios.Length; i++) r.Ratios[i] = -1;

            r.Active = sc.Active;
            r.State = sc.State;
            r.ActiveTab = sc.ActiveTab;
            r.Menu = sc.MenuOpen;

            // H lines are computed against the initial layout
            Layout L0 = Build(sc, null);
            for (int i = 0; i < sc.Hits.Count; i++)
                r.Hits.Add(HitTest(sc, L0, sc.Hits[i][0], sc.Hits[i][1], sc.State, sc.MenuOpen));
            for (int i = 0; i < L0.Splits.Count; i++)
            {
                int id = ToInt(L0.Splits[i].Id);
                if (id >= 0 && id < r.Ratios.Length) r.Ratios[id] = L0.Splits[i].Ratio;
            }

            foreach (Event e in events)
            {
                int px = ToInt(e.A), py = ToInt(e.B);
                if (e.Type == "down")
                {
                    Layout Lc = Build(sc, r.Ratios);
                    string tok = HitTest(sc, Lc, px, py, r.State, r.Menu);
                    if (r.Active == 0)
                    {
                        r.Active = 1;
                        OpPush(r, "activate");
                    }
                    if (r.Menu != 0 && !tok.StartsWith("menu", StringComparison.Ordinal))
                    {
                        r.Menu = 0;
                        OpPush(r, "menu.close");
                        Lc = Build(sc, r.Ratios);
                        tok = HitTest(sc, Lc, px, py, r.State, r.Menu);
                    }
                    if (tok == "caption" || tok == "tabstrip")
                    {
                        drag.Mode = DragMove;
                        drag.LastX = px; drag.LastY = py; drag.Snapped = false;
                        OpPush(r, "drag.start move");
                    }
                    else if (tok.StartsWith("resize.", StringComparison.Ordinal))
                    {
                        drag.Mode = DragResize;
                        drag.Edge = tok.Substring(7);
                        drag.LastX = px; drag.LastY = py;
                        OpPush(r, "resize.start " + drag.Edge);
                    }
                    else if (tok == "button.min")
                    {
                        r.State = "minimized";
                        OpPush(r, "minimize");
                    }
                    else if (tok == "button.max")
                    {
                        if (r.State == "maximized") { r.State = "normal"; OpPush(r, "restore"); }
                        else { r.State = "maximized"; OpPush(r, "maximize"); }
                    }
                    else if (tok == "button.close")
                    {
                        OpPush(r, "close");
                    }
                    else if (tok.StartsWith("tabclose.", StringComparison.Ordinal))
                    {
                        int i = ToInt(tok.Substring(9));
                        OpPush(r, "close-tab " + i);
                        if (i >= 0 && i < sc.Tabs.Count) sc.Tabs.RemoveAt(i);
                        r.ActiveTab = Clamp(r.ActiveTab, 0, Math.Max(0, sc.Tabs.Count - 1));
                        if (sc.Tabs.Count == 0) OpPush(r, "close");
                    }
                    else if (tok.StartsWith("tab.", StringComparison.Ordinal))
                    {
                        r.ActiveTab = ToInt(tok.Substring(4));
                        OpPush(r, "activate-tab " + r.ActiveTab);
                    }
                    else if (tok.StartsWith("splitter.", StringComparison.Ordinal))
                    {
                        drag.Mode = DragSplitter;
                        drag.Sid = tok.Substring(9);
                        drag.LastX = px; drag.LastY = py;
                        OpPush(r, "splitter.start " + drag.Sid);
                    }
                    else if (tok.StartsWith("panelheader.", StringComparison.Ordinal))
                    {
                        OpPush(r, "panel.drag " + tok.Substring(12));
                    }
                    else if (tok.StartsWith("menu.", StringComparison.Ordinal))
                    {
                        OpPush(r, "menu.command " + tok.Substring(5));
                        r.Menu = 0;
                    }
                }
                else if (e.Type == "move")
                {
                    if (drag.Mode == DragMove)
                    {
                        int dx = px - drag.LastX, dy = py - drag.LastY;
                        drag.LastX = px; drag.LastY = py;
                        OpPush(r, "window.move " + dx + " " + dy);
                        if (!drag.Snapped)
                        {
                            if (py <= 6) { OpPush(r, "snap.top"); drag.Snapped = true; }
                            else if (px <= 6) { OpPush(r, "snap.left"); drag.Snapped = true; }
                            else if (px >= sc.W - 6) { OpPush(r, "snap.right"); drag.Snapped = true; }
                        }
                    }
                    else if (drag.Mode == DragResize)
                    {
                        int dx = px - drag.LastX, dy = py - drag.LastY;
                        drag.LastX = px; drag.LastY = py;
                        OpPush(r, "resize " + drag.Edge + " " + dx + " " + dy);
                    }
                    else if (drag.Mode == DragSplitter)
                    {
                        Layout Lc = Build(sc, r.Ratios);
                        Split sp = FindSplit(Lc, drag.Sid);
                        if (sp != null)
                        {
                            int pos = sp.Axis == 'h' ? px - sp.Box.X : py - sp.Box.Y;
                            int ratio = Clamp(FDiv(1000 * pos + FDiv(sp.Avail, 2), sp.Avail), 200, 800);
                            int sid = ToInt(drag.Sid);
                            if (sid >= 0 && sid < r.Ratios.Length) r.Ratios[sid] = ratio;
                            OpPush(r, "splitter " + drag.Sid + " " + ratio);
                        }
                    }
                    else
                    {
                        Layout Lc = Build(sc, r.Ratios);
                        string tok = HitTest(sc, Lc, px, py, r.State, r.Menu);
                        if (hover == null || tok != hover)
                        {
                            hover = tok;
                            OpPush(r, "hover " + tok);
                        }
                    }
                }
                else if (e.Type == "up")
                {
                    if (drag.Mode != DragNone)
                    {
                        OpPush(r, (drag.Mode == DragMove ? "drag" : drag.Mode == DragResize ? "resize" : "splitter") + ".end");
                        drag.Mode = DragNone;
                    }
                }
                else if (e.Type == "dbl")
                {
                    Layout Lc = Build(sc, r.Ratios);
                    string tok = HitTest(sc, Lc, px, py, r.State, r.Menu);
                    if (tok == "caption" || tok == "tabstrip")
                    {
                        if (r.State == "maximized") { r.State = "normal"; OpPush(r, "restore"); }
                        else { r.State = "maximized"; OpPush(r, "maximize"); }
                    }
                }
                else if (e.Type == "key")
                {
                    if (e.A == "Escape" && r.Menu != 0)
                    {
                        r.Menu = 0;
                        OpPush(r, "menu.close");
                    }
                    else if (e.A == "F11")
                    {
                        if (r.State == "maximized") { r.State = "normal"; OpPush(r, "restore"); }
                        else { r.State = "maximized"; OpPush(r, "maximize"); }
                    }
                }
            }
            r.Layout = Build(sc, r.Ratios);
            return r;
        }

        private static void OpPush(RunResult r, string op)
        {
            if (r.Ops.Count < 256) r.Ops.Add(op);
        }

        // Canonical BWRE/1 text (spec section 8).
        public static string Emit(Scene sc, List<Event> events, string lang)
        {
            RunResult r = Run(sc, events);
            StringBuilder sb = new StringBuilder();
            sb.Append(Spec).Append(' ').Append(lang).Append('\n');
            for (int i = 0; i < r.Layout.Rects.Count; i++)
            {
                Rect rc = r.Layout.Rects[i];
                sb.Append("L ").Append(rc.Id).Append(' ').Append(rc.Role).Append(' ')
                  .Append(rc.X).Append(' ').Append(rc.Y).Append(' ')
                  .Append(rc.W).Append(' ').Append(rc.H).Append('\n');
            }
            for (int i = 0; i < r.Hits.Count; i++)
                sb.Append("H ").Append(sc.Hits[i][0]).Append(' ').Append(sc.Hits[i][1])
                  .Append(' ').Append(r.Hits[i]).Append('\n');
            for (int i = 0; i < r.Ops.Count; i++)
                sb.Append("O ").Append(r.Ops[i]).Append('\n');
            sb.Append("S active=").Append(r.Active != 0 ? 1 : 0)
              .Append(" state=").Append(r.State)
              .Append(" tab=").Append(r.ActiveTab)
              .Append(" menu=").Append(r.Menu != 0 ? 1 : 0)
              .Append(" ratios=");
            if (r.Layout.Splits.Count == 0)
            {
                sb.Append('-');
            }
            else
            {
                for (int i = 0; i < r.Layout.Splits.Count; i++)
                {
                    Split s = r.Layout.Splits[i];
                    int sid = ToInt(s.Id);
                    int ratio = (sid >= 0 && sid < r.Ratios.Length && r.Ratios[sid] >= 0) ? r.Ratios[sid] : s.Ratio;
                    if (i > 0) sb.Append(';');
                    sb.Append(s.Id).Append(':').Append(ratio);
                }
            }
            sb.Append('\n').Append("END\n");
            return sb.ToString();
        }

        public static string ReadFile(string path)
        {
            return File.ReadAllText(path, Encoding.UTF8);
        }
    }
}
