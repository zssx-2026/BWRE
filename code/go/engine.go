// Package bwre implements the BWRE/1 self-rendered window engine:
// deterministic integer layout, hit-testing and the interaction state machine.
package bwre

import (
	"strconv"
	"strings"
	"unicode/utf8"
)

// Spec is the specification version reported on the first output line.
const Spec = "BWRE/1"

const (
	minChild = 120 // minimum child size of a split
	resizePx = 6   // resize border thickness
)

// Rect is one emitted layout rectangle.
type Rect struct {
	ID   string
	Role string
	X, Y, W, H int
}

// Split is a split node recorded while laying out (ID is emission order).
type Split struct {
	ID    string
	Axis  string
	Ratio int
	Rect  Rect
	SRect Rect
	Avail int
}

// Metrics are the numeric theme tokens used by layout.
type Metrics struct {
	TitleH, TabH, PanelH, StatusH, SplitW, BtnW, Radius int
}

// DockNode is one node of the dock tree.
type DockNode struct {
	Kind     string // "panel" or "split"
	Name     string
	Axis     string // "h" or "v"
	Ratio    int    // permille
	Children []*DockNode
}

// HitPoint is one scene hit-test probe.
type HitPoint struct{ X, Y int }

// Scene is a parsed .scene file.
type Scene struct {
	ID        string
	W, H, DPI int
	State     string
	Active    int
	Title     string
	Theme     map[string]string
	Dock      *DockNode
	Tabs      []string
	ActiveTab int
	MenuOpen  int
	MenuItems []string
	Hits      []HitPoint
}

// Event is one parsed .events line.
type Event struct{ Type, A, B, C string }

// Layout is the result of laying a scene out.
type Layout struct {
	Rects  []Rect
	Splits []Split
	M      Metrics
}

func defaultTheme() map[string]string {
	return map[string]string{
		"bg": "#1b1b1b", "chrome": "#2b2b2b", "border": "#0e0e0e", "text": "#d6d6d6",
		"accent": "#2d7ff9", "panel": "#232323", "panelHeader": "#2f2f2f",
		"tabActive": "#3a3a3a", "tabIdle": "#262626", "btnHover": "#3f3f3f",
		"radius": "8", "titleH": "40", "tabH": "32", "panelH": "28", "statusH": "24",
		"splitW": "6", "btnW": "46",
	}
}

func isSpace(c byte) bool {
	return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\v' || c == '\f'
}

// tokenize splits one line into tokens; a double-quoted token may contain
// spaces and uses backslash as an escape for the next character.
func tokenize(line string) []string {
	var out []string
	i, n := 0, len(line)
	for i < n {
		for i < n && isSpace(line[i]) {
			i++
		}
		if i >= n {
			break
		}
		if line[i] == '"' {
			i++
			var b strings.Builder
			for i < n && line[i] != '"' {
				if line[i] == '\\' && i+1 < n {
					i++
				}
				b.WriteByte(line[i])
				i++
			}
			i++
			out = append(out, b.String())
		} else {
			start := i
			for i < n && !isSpace(line[i]) {
				i++
			}
			out = append(out, line[start:i])
		}
	}
	return out
}

// Permille parses a decimal ratio string into integer permille without floats:
// "0.72" -> 720, "1" -> 1000, ".5" -> 500.
func Permille(s string) int {
	s = strings.TrimSpace(s)
	neg := false
	if strings.HasPrefix(s, "-") {
		neg = true
		s = s[1:]
	}
	ip, fp := s, ""
	if dot := strings.IndexByte(s, '.'); dot >= 0 {
		ip, fp = s[:dot], s[dot+1:]
	}
	if ip == "" {
		ip = "0"
	}
	for len(fp) < 3 {
		fp += "0"
	}
	if len(fp) > 3 {
		fp = fp[:3]
	}
	a, _ := strconv.Atoi(ip)
	b, _ := strconv.Atoi(fp)
	v := a*1000 + b
	if neg {
		return -v
	}
	return v
}

func atoi(s string) int {
	n, err := strconv.Atoi(strings.TrimSpace(s))
	if err != nil {
		return 0
	}
	return n
}

func at(t []string, i int) string {
	if i < len(t) {
		return t[i]
	}
	return ""
}

// ParseScene parses the .scene grammar (section 2 of the spec).
func ParseScene(text string) *Scene {
	sc := &Scene{
		ID: "scene", W: 800, H: 600, DPI: 1, State: "normal", Active: 1, Title: "BWRE",
		Theme: defaultTheme(), Tabs: []string{}, MenuItems: []string{}, Hits: []HitPoint{},
	}
	stack := map[int]*DockNode{}
	for _, raw := range strings.Split(text, "\n") {
		line := strings.TrimSpace(raw)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		t := tokenize(line)
		if len(t) == 0 {
			continue
		}
		switch t[0] {
		case "scene":
			if len(t) > 1 {
				sc.ID = t[1]
			}
			if len(t) > 2 {
				sc.W = atoi(t[2])
			}
			if len(t) > 3 {
				sc.H = atoi(t[3])
			}
			if len(t) > 4 {
				sc.DPI = atoi(t[4])
			}
			if len(t) > 5 {
				sc.State = t[5]
			}
			if len(t) > 6 {
				sc.Active = atoi(t[6])
			}
			if len(t) > 7 {
				sc.Title = t[7]
			}
		case "theme":
			for _, kv := range t[1:] {
				if p := strings.IndexByte(kv, '='); p > 0 {
					sc.Theme[kv[:p]] = kv[p+1:]
				}
			}
		case "dock":
			depth := atoi(at(t, 1))
			var node *DockNode
			if at(t, 2) == "panel" {
				node = &DockNode{Kind: "panel", Name: at(t, 3)}
			} else {
				node = &DockNode{Kind: "split", Axis: at(t, 2), Ratio: Permille(at(t, 3))}
			}
			for k := range stack {
				if k >= depth {
					delete(stack, k)
				}
			}
			if depth == 0 {
				sc.Dock = node
			} else {
				parent := stack[depth-1]
				if parent == nil || parent.Kind != "split" {
					panic("dock: bad parent depth")
				}
				parent.Children = append(parent.Children, node)
			}
			stack[depth] = node
		case "tabs":
			sc.Tabs = append([]string{}, t[2:]...)
		case "active":
			sc.ActiveTab = atoi(at(t, 1))
		case "menu":
			sc.MenuOpen = atoi(at(t, 1))
			if len(t) > 3 {
				sc.MenuItems = append([]string{}, t[3:]...)
			} else {
				sc.MenuItems = []string{}
			}
		case "hits":
			sc.Hits = []HitPoint{}
		case "hit":
			sc.Hits = append(sc.Hits, HitPoint{atoi(at(t, 1)), atoi(at(t, 2))})
		}
	}
	return sc
}

// ParseEvents parses the .events grammar (section 6 of the spec).
func ParseEvents(text string) []Event {
	ev := []Event{}
	for _, raw := range strings.Split(text, "\n") {
		line := strings.TrimSpace(raw)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		t := tokenize(line)
		if len(t) == 0 {
			continue
		}
		ev = append(ev, Event{Type: t[0], A: at(t, 1), B: at(t, 2), C: at(t, 3)})
	}
	return ev
}

// Metrics extracts the numeric theme tokens.
func (sc *Scene) Metrics() Metrics {
	get := func(k string, def int) int {
		if v, ok := sc.Theme[k]; ok {
			if n, err := strconv.Atoi(strings.TrimSpace(v)); err == nil {
				return n
			}
		}
		return def
	}
	return Metrics{
		TitleH: get("titleH", 40), TabH: get("tabH", 32), PanelH: get("panelH", 28),
		StatusH: get("statusH", 24), SplitW: get("splitW", 6), BtnW: get("btnW", 46),
		Radius: get("radius", 8),
	}
}

func clampInt(v, a, b int) int {
	if v < a {
		return a
	}
	if v > b {
		return b
	}
	return v
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}

// floorDiv is integer floor division (Go truncates toward zero).
func floorDiv(a, b int) int {
	q := a / b
	if a%b != 0 && (a < 0) != (b < 0) {
		q--
	}
	return q
}

func itoa(v int) string { return strconv.Itoa(v) }

// LayoutScene emits the rectangles of section 4 in normative order.
// ratios optionally overrides split ratios by splitter id (string form).
func LayoutScene(sc *Scene, ratios map[string]int) *Layout {
	m := sc.Metrics()
	L := &Layout{M: m}
	push := func(id, role string, x, y, w, h int) {
		L.Rects = append(L.Rects, Rect{ID: id, Role: role, X: x, Y: y, W: w, H: h})
	}
	W, H := sc.W, sc.H
	push("frame", "frame", 0, 0, W, H)
	push("titlebar", "titlebar", 0, 0, W, m.TitleH)
	bw := m.BtnW
	push("button.min", "button", W-3*bw, 0, bw, m.TitleH)
	push("button.max", "button", W-2*bw, 0, bw, m.TitleH)
	push("button.close", "button", W-bw, 0, bw, m.TitleH)
	push("tabstrip", "tabstrip", 0, m.TitleH, W, m.TabH)

	tx := 8
	for i, label := range sc.Tabs {
		tw := clampInt(60+7*utf8.RuneCountInString(label), 120, 220)
		if tx+tw > W-8 {
			tw = W - 8 - tx
			if tw < 0 {
				tw = 0
			}
		}
		ty := m.TitleH
		push("tab."+itoa(i), "tab", tx, ty, tw, m.TabH)
		push("tabclose."+itoa(i), "tabclose", tx+tw-24, ty+floorDiv(m.TabH-16, 2), 16, 16)
		tx += tw + 2
	}

	push("statusbar", "statusbar", 0, H-m.StatusH, W, m.StatusH)
	dy := m.TitleH + m.TabH
	dh := H - dy - m.StatusH
	push("docarea", "docarea", 0, dy, W, dh)

	var walk func(node *DockNode, r Rect)
	walk = func(node *DockNode, r Rect) {
		if node.Kind == "panel" {
			push("panel."+node.Name, "panel", r.X, r.Y, r.W, r.H)
			push("panelheader."+node.Name, "panelheader", r.X, r.Y, r.W, m.PanelH)
			return
		}
		horiz := node.Axis == "h"
		size := r.W
		if !horiz {
			size = r.H
		}
		avail := size - m.SplitW
		ratio := node.Ratio
		if ratios != nil {
			if v, ok := ratios[itoa(len(L.Splits)+1)]; ok {
				ratio = v
			}
		}
		a := floorDiv(avail*ratio+500, 1000)
		lo := minInt(minChild, avail)
		hi := avail - minInt(minChild, avail)
		a = clampInt(a, lo, hi)
		var aRect, sRect, bRect Rect
		if horiz {
			aRect = Rect{X: r.X, Y: r.Y, W: a, H: r.H}
			sRect = Rect{X: r.X + a, Y: r.Y, W: m.SplitW, H: r.H}
			bRect = Rect{X: r.X + a + m.SplitW, Y: r.Y, W: avail - a, H: r.H}
		} else {
			aRect = Rect{X: r.X, Y: r.Y, W: r.W, H: a}
			sRect = Rect{X: r.X, Y: r.Y + a, W: r.W, H: m.SplitW}
			bRect = Rect{X: r.X, Y: r.Y + a + m.SplitW, W: r.W, H: avail - a}
		}
		sid := itoa(len(L.Splits) + 1)
		L.Splits = append(L.Splits, Split{ID: sid, Axis: node.Axis, Ratio: ratio, Rect: r, SRect: sRect, Avail: avail})
		walk(node.Children[0], aRect)
		push("splitter."+sid, "splitter", sRect.X, sRect.Y, sRect.W, sRect.H)
		walk(node.Children[1], bRect)
	}
	if sc.Dock != nil {
		walk(sc.Dock, Rect{X: 0, Y: dy, W: W, H: dh})
	}

	if sc.MenuOpen != 0 {
		const mh, mw = 32, 200
		push("menu", "menu", 8, m.TitleH, mw, mh*len(sc.MenuItems))
		for i := range sc.MenuItems {
			push("menu."+itoa(i), "menuitem", 8, m.TitleH+i*mh, mw, mh)
		}
	}
	return L
}

func inside(r *Rect, x, y int) bool {
	return r != nil && x >= r.X && y >= r.Y && x < r.X+r.W && y < r.Y+r.H
}

// HitTest returns the first matching token in normative priority order.
// state is normal|maximized|minimized, menuOpen is 0|1.
func HitTest(sc *Scene, L *Layout, x, y int, state string, menuOpen int) string {
	find := func(id string) *Rect {
		for i := range L.Rects {
			if L.Rects[i].ID == id {
				return &L.Rects[i]
			}
		}
		return nil
	}
	if menuOpen != 0 {
		if menu := find("menu"); menu != nil && inside(menu, x, y) {
			for i := range sc.MenuItems {
				it := find("menu." + itoa(i))
				if it != nil && inside(it, x, y) {
					return "menu." + itoa(i)
				}
			}
			return "menu"
		}
	}
	if state == "normal" && x >= 0 && x < sc.W && y >= 0 && y < sc.H {
		const e = resizePx
		l, r := x < e, x >= sc.W-e
		t, b := y < e, y >= sc.H-e
		if t && l {
			return "resize.nw"
		}
		if t && r {
			return "resize.ne"
		}
		if b && l {
			return "resize.sw"
		}
		if b && r {
			return "resize.se"
		}
		if t {
			return "resize.n"
		}
		if b {
			return "resize.s"
		}
		if l {
			return "resize.w"
		}
		if r {
			return "resize.e"
		}
	}
	for _, id := range []string{"button.close", "button.max", "button.min"} {
		if r := find(id); inside(r, x, y) {
			return id
		}
	}
	for i := range sc.Tabs {
		if c := find("tabclose." + itoa(i)); inside(c, x, y) {
			return "tabclose." + itoa(i)
		}
		if t := find("tab." + itoa(i)); inside(t, x, y) {
			return "tab." + itoa(i)
		}
	}
	for _, s := range L.Splits {
		if inside(&s.SRect, x, y) {
			return "splitter." + s.ID
		}
	}
	for i := range L.Rects {
		r := &L.Rects[i]
		if r.Role == "panelheader" && inside(r, x, y) {
			return "panelheader." + r.ID[12:]
		}
	}
	if ts := find("tabstrip"); inside(ts, x, y) {
		return "tabstrip"
	}
	if tb := find("titlebar"); inside(tb, x, y) {
		return "caption"
	}
	if sb := find("statusbar"); inside(sb, x, y) {
		return "statusbar"
	}
	if x >= 0 && y >= 0 && x < sc.W && y < sc.H {
		return "client"
	}
	return "outside"
}

// RunState is the interaction state after all events.
type RunState struct {
	Active    int
	State     string
	ActiveTab int
	Menu      int
}

// RunResult is the canonical result of a scene plus its events.
type RunResult struct {
	Lines  []string
	State  RunState
	Ratios map[string]int
	Ops    []string
	Layout *Layout
}

type dragState struct {
	mode    string // move|resize|splitter
	edge    string
	sid     string
	lastX   int
	lastY   int
	snapped bool
}

// Run executes the interaction state machine of section 6.
func Run(sc *Scene, events []Event) *RunResult {
	work := *sc // scene copy: closing a tab mutates it, as in the reference
	L0 := LayoutScene(&work, nil)
	hits := make([]string, len(sc.Hits))
	for i, h := range sc.Hits {
		hits[i] = HitTest(&work, L0, h.X, h.Y, work.State, work.MenuOpen)
	}

	st := RunState{Active: sc.Active, State: sc.State, ActiveTab: sc.ActiveTab, Menu: sc.MenuOpen}
	ratios := map[string]int{}
	for _, s := range L0.Splits {
		ratios[s.ID] = s.Ratio
	}
	ops := []string{}
	var drag *dragState
	hover := ""
	hasHover := false
	W := sc.W

	for _, e := range events {
		x, y := atoi(e.A), atoi(e.B)
		switch e.Type {
		case "down":
			tok := HitTest(&work, LayoutScene(&work, ratios), x, y, st.State, st.Menu)
			if st.Active == 0 {
				st.Active = 1
				ops = append(ops, "activate")
			}
			if st.Menu != 0 && !strings.HasPrefix(tok, "menu") {
				st.Menu = 0
				ops = append(ops, "menu.close")
				tok = HitTest(&work, LayoutScene(&work, ratios), x, y, st.State, st.Menu)
			}
			switch {
			case tok == "caption" || tok == "tabstrip":
				drag = &dragState{mode: "move", lastX: x, lastY: y}
				ops = append(ops, "drag.start move")
			case strings.HasPrefix(tok, "resize."):
				edge := tok[len("resize."):]
				drag = &dragState{mode: "resize", edge: edge, lastX: x, lastY: y}
				ops = append(ops, "resize.start "+edge)
			case tok == "button.min":
				st.State = "minimized"
				ops = append(ops, "minimize")
			case tok == "button.max":
				if st.State == "maximized" {
					st.State = "normal"
					ops = append(ops, "restore")
				} else {
					st.State = "maximized"
					ops = append(ops, "maximize")
				}
			case tok == "button.close":
				ops = append(ops, "close")
			case strings.HasPrefix(tok, "tabclose."):
				i := atoi(tok[len("tabclose."):])
				ops = append(ops, "close-tab "+itoa(i))
				tabs := make([]string, 0, len(work.Tabs))
				for k, t := range work.Tabs {
					if k != i {
						tabs = append(tabs, t)
					}
				}
				work.Tabs = tabs
				st.ActiveTab = clampInt(st.ActiveTab, 0, maxInt(0, len(work.Tabs)-1))
				if len(work.Tabs) == 0 {
					ops = append(ops, "close")
				}
			case strings.HasPrefix(tok, "tab."):
				st.ActiveTab = atoi(tok[len("tab."):])
				ops = append(ops, "activate-tab "+itoa(st.ActiveTab))
			case strings.HasPrefix(tok, "splitter."):
				sid := tok[len("splitter."):]
				drag = &dragState{mode: "splitter", sid: sid, lastX: x, lastY: y}
				ops = append(ops, "splitter.start "+sid)
			case strings.HasPrefix(tok, "panelheader."):
				ops = append(ops, "panel.drag "+tok[len("panelheader."):])
			case strings.HasPrefix(tok, "menu."):
				ops = append(ops, "menu.command "+tok[len("menu."):])
				st.Menu = 0
			}
		case "move":
			if drag != nil && drag.mode == "move" {
				dx, dy := x-drag.lastX, y-drag.lastY
				drag.lastX, drag.lastY = x, y
				ops = append(ops, "window.move "+itoa(dx)+" "+itoa(dy))
				if !drag.snapped {
					// snap latch: only the first edge crossing of a drag fires
					if y <= 6 {
						ops = append(ops, "snap.top")
						drag.snapped = true
					} else if x <= 6 {
						ops = append(ops, "snap.left")
						drag.snapped = true
					} else if x >= W-6 {
						ops = append(ops, "snap.right")
						drag.snapped = true
					}
				}
			} else if drag != nil && drag.mode == "resize" {
				dx, dy := x-drag.lastX, y-drag.lastY
				drag.lastX, drag.lastY = x, y
				ops = append(ops, "resize "+drag.edge+" "+itoa(dx)+" "+itoa(dy))
			} else if drag != nil && drag.mode == "splitter" {
				Lc := LayoutScene(&work, ratios)
				var sp *Split
				for i := range Lc.Splits {
					if Lc.Splits[i].ID == drag.sid {
						sp = &Lc.Splits[i]
						break
					}
				}
				if sp != nil {
					pos := x - sp.Rect.X
					if sp.Axis != "h" {
						pos = y - sp.Rect.Y
					}
					ratio := clampInt(floorDiv(1000*pos+floorDiv(sp.Avail, 2), sp.Avail), 200, 800)
					ratios[drag.sid] = ratio
					ops = append(ops, "splitter "+drag.sid+" "+itoa(ratio))
				}
			} else {
				tok := HitTest(&work, LayoutScene(&work, ratios), x, y, st.State, st.Menu)
				if !hasHover || tok != hover {
					hover = tok
					hasHover = true
					ops = append(ops, "hover "+tok)
				}
			}
		case "up":
			if drag != nil {
				name := drag.mode
				if name == "move" {
					name = "drag"
				}
				ops = append(ops, name+".end")
				drag = nil
			}
		case "dbl":
			tok := HitTest(&work, LayoutScene(&work, ratios), x, y, st.State, st.Menu)
			if tok == "caption" || tok == "tabstrip" {
				if st.State == "maximized" {
					st.State = "normal"
					ops = append(ops, "restore")
				} else {
					st.State = "maximized"
					ops = append(ops, "maximize")
				}
			}
		case "key":
			if e.A == "Escape" && st.Menu != 0 {
				st.Menu = 0
				ops = append(ops, "menu.close")
			} else if e.A == "F11" {
				if st.State == "maximized" {
					st.State = "normal"
					ops = append(ops, "restore")
				} else {
					st.State = "maximized"
					ops = append(ops, "maximize")
				}
			}
		}
	}

	L := LayoutScene(&work, ratios)
	lines := []string{}
	for _, r := range L.Rects {
		lines = append(lines, "L "+r.ID+" "+r.Role+" "+itoa(r.X)+" "+itoa(r.Y)+" "+itoa(r.W)+" "+itoa(r.H))
	}
	for i, h := range sc.Hits {
		lines = append(lines, "H "+itoa(h.X)+" "+itoa(h.Y)+" "+hits[i])
	}
	for _, o := range ops {
		lines = append(lines, "O "+o)
	}
	parts := make([]string, 0, len(L.Splits))
	for _, s := range L.Splits {
		parts = append(parts, s.ID+":"+itoa(ratios[s.ID]))
	}
	rat := strings.Join(parts, ";")
	if rat == "" {
		rat = "-"
	}
	active := 0
	if st.Active != 0 {
		active = 1
	}
	lines = append(lines, "S active="+itoa(active)+" state="+st.State+" tab="+itoa(st.ActiveTab)+
		" menu="+itoa(st.Menu)+" ratios="+rat)
	return &RunResult{Lines: lines, State: st, Ratios: ratios, Ops: ops, Layout: L}
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

// Canonical renders the byte-exact output of section 8.
func Canonical(sc *Scene, events []Event, lang string) string {
	res := Run(sc, events)
	return Spec + " " + lang + "\n" + strings.Join(res.Lines, "\n") + "\nEND\n"
}
