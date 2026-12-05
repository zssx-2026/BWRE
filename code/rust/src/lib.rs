//! BWRE/1 engine: deterministic integer layout, hit-testing and the
//! interaction state machine for Adobe-style self-rendered windows.
//!
//! All ratios are integer permille (0.72 -> 720); no floating point is used.

use std::collections::HashMap;

pub const SPEC: &str = "BWRE/1";
const MIN_CHILD: i32 = 120;
const RESIZE: i32 = 6;

/// One emitted layout rectangle.
#[derive(Clone, Debug)]
pub struct Rect {
    pub id: String,
    pub role: String,
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
}

/// One split node recorded while laying out (id = emission order).
#[derive(Clone, Debug)]
pub struct Split {
    pub id: String,
    pub axis: String,
    pub ratio: i32,
    pub rect: Rect,
    pub srect: Rect,
    pub avail: i32,
}

/// Numeric theme tokens used by layout.
#[derive(Clone, Copy, Debug, Default)]
pub struct Metrics {
    pub title_h: i32,
    pub tab_h: i32,
    pub panel_h: i32,
    pub status_h: i32,
    pub split_w: i32,
    pub btn_w: i32,
    pub radius: i32,
}

/// One node of the dock tree; children are indices into Scene::dock_nodes.
#[derive(Clone, Debug)]
pub struct DockNode {
    pub kind: String,
    pub name: String,
    pub axis: String,
    pub ratio: i32,
    pub children: Vec<usize>,
}

/// One scene hit-test probe.
#[derive(Clone, Copy, Debug)]
pub struct HitPoint {
    pub x: i32,
    pub y: i32,
}

/// A parsed .scene file.
#[derive(Clone, Debug)]
pub struct Scene {
    pub id: String,
    pub w: i32,
    pub h: i32,
    pub dpi: i32,
    pub state: String,
    pub active: i32,
    pub title: String,
    pub theme: HashMap<String, String>,
    pub dock: Option<usize>,
    pub dock_nodes: Vec<DockNode>,
    pub tabs: Vec<String>,
    pub active_tab: i32,
    pub menu_open: i32,
    pub menu_items: Vec<String>,
    pub hits: Vec<HitPoint>,
}

/// One parsed .events line.
#[derive(Clone, Debug, Default)]
pub struct Event {
    pub typ: String,
    pub a: String,
    pub b: String,
    pub c: String,
}

/// Result of laying a scene out.
pub struct Layout {
    pub rects: Vec<Rect>,
    pub splits: Vec<Split>,
    pub m: Metrics,
}

fn default_theme() -> HashMap<String, String> {
    let mut t = HashMap::new();
    for (k, v) in [
        ("bg", "#1b1b1b"), ("chrome", "#2b2b2b"), ("border", "#0e0e0e"),
        ("text", "#d6d6d6"), ("accent", "#2d7ff9"), ("panel", "#232323"),
        ("panelHeader", "#2f2f2f"), ("tabActive", "#3a3a3a"), ("tabIdle", "#262626"),
        ("btnHover", "#3f3f3f"), ("radius", "8"), ("titleH", "40"), ("tabH", "32"),
        ("panelH", "28"), ("statusH", "24"), ("splitW", "6"), ("btnW", "46"),
    ] {
        t.insert(k.to_string(), v.to_string());
    }
    t
}

fn is_space(c: char) -> bool {
    c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\u{b}' || c == '\u{c}'
}

/// Splits one line into tokens; a double-quoted token may contain spaces and
/// uses backslash to escape the next character.
pub fn tokenize(line: &str) -> Vec<String> {
    let chars: Vec<char> = line.chars().collect();
    let mut out = Vec::new();
    let mut i = 0usize;
    let n = chars.len();
    while i < n {
        while i < n && is_space(chars[i]) {
            i += 1;
        }
        if i >= n {
            break;
        }
        if chars[i] == '"' {
            i += 1;
            let mut s = String::new();
            while i < n && chars[i] != '"' {
                if chars[i] == '\\' && i + 1 < n {
                    i += 1;
                }
                s.push(chars[i]);
                i += 1;
            }
            i += 1;
            out.push(s);
        } else {
            let mut s = String::new();
            while i < n && !is_space(chars[i]) {
                s.push(chars[i]);
                i += 1;
            }
            out.push(s);
        }
    }
    out
}

/// Parses a decimal ratio string into integer permille without floats.
pub fn permille(s: &str) -> i32 {
    let s = s.trim();
    let (neg, s) = match s.strip_prefix('-') {
        Some(rest) => (true, rest),
        None => (false, s),
    };
    let (ip, fp) = match s.find('.') {
        Some(d) => (&s[..d], &s[d + 1..]),
        None => (s, ""),
    };
    let ip = if ip.is_empty() { "0" } else { ip };
    let mut fp = fp.to_string();
    while fp.len() < 3 {
        fp.push('0');
    }
    let fp = &fp[..3];
    let a: i32 = ip.parse().unwrap_or(0);
    let b: i32 = fp.parse().unwrap_or(0);
    let v = a * 1000 + b;
    if neg {
        -v
    } else {
        v
    }
}

fn atoi(s: &str) -> i32 {
    s.trim().parse().unwrap_or(0)
}

fn at(t: &[String], i: usize) -> String {
    t.get(i).cloned().unwrap_or_default()
}

/// Parses the .scene grammar.
pub fn parse_scene(text: &str) -> Scene {
    let mut sc = Scene {
        id: "scene".to_string(),
        w: 800,
        h: 600,
        dpi: 1,
        state: "normal".to_string(),
        active: 1,
        title: "BWRE".to_string(),
        theme: default_theme(),
        dock: None,
        dock_nodes: Vec::new(),
        tabs: Vec::new(),
        active_tab: 0,
        menu_open: 0,
        menu_items: Vec::new(),
        hits: Vec::new(),
    };
    let mut stack: Vec<usize> = Vec::new();
    for raw in text.split('\n') {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let t = tokenize(line);
        if t.is_empty() {
            continue;
        }
        match t[0].as_str() {
            "scene" => {
                if t.len() > 1 {
                    sc.id = t[1].clone();
                }
                if t.len() > 2 {
                    sc.w = atoi(&t[2]);
                }
                if t.len() > 3 {
                    sc.h = atoi(&t[3]);
                }
                if t.len() > 4 {
                    sc.dpi = atoi(&t[4]);
                }
                if t.len() > 5 {
                    sc.state = t[5].clone();
                }
                if t.len() > 6 {
                    sc.active = atoi(&t[6]);
                }
                if t.len() > 7 {
                    sc.title = t[7].clone();
                }
            }
            "theme" => {
                for kv in &t[1..] {
                    if let Some(p) = kv.find('=') {
                        if p > 0 {
                            sc.theme.insert(kv[..p].to_string(), kv[p + 1..].to_string());
                        }
                    }
                }
            }
            "dock" => {
                let depth = atoi(&at(&t, 1));
                let node = if at(&t, 2) == "panel" {
                    DockNode {
                        kind: "panel".to_string(),
                        name: at(&t, 3),
                        axis: String::new(),
                        ratio: 0,
                        children: Vec::new(),
                    }
                } else {
                    DockNode {
                        kind: "split".to_string(),
                        name: String::new(),
                        axis: at(&t, 2),
                        ratio: permille(&at(&t, 3)),
                        children: Vec::new(),
                    }
                };
                if depth < 0 {
                    panic!("dock: bad depth");
                }
                let depth = depth as usize;
                let idx = sc.dock_nodes.len();
                sc.dock_nodes.push(node);
                if depth == 0 {
                    sc.dock = Some(idx);
                } else {
                    if depth > stack.len() {
                        panic!("dock: bad parent depth {}", depth);
                    }
                    let pi = stack[depth - 1];
                    if sc.dock_nodes[pi].kind != "split" {
                        panic!("dock: bad parent depth {}", depth);
                    }
                    sc.dock_nodes[pi].children.push(idx);
                }
                stack.truncate(depth);
                stack.push(idx);
            }
            "tabs" => {
                sc.tabs = if t.len() > 2 { t[2..].to_vec() } else { Vec::new() };
            }
            "active" => sc.active_tab = atoi(&at(&t, 1)),
            "menu" => {
                sc.menu_open = atoi(&at(&t, 1));
                sc.menu_items = if t.len() > 3 { t[3..].to_vec() } else { Vec::new() };
            }
            "hits" => sc.hits.clear(),
            "hit" => sc.hits.push(HitPoint {
                x: atoi(&at(&t, 1)),
                y: atoi(&at(&t, 2)),
            }),
            _ => {}
        }
    }
    sc
}

/// Parses the .events grammar.
pub fn parse_events(text: &str) -> Vec<Event> {
    let mut ev = Vec::new();
    for raw in text.split('\n') {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let t = tokenize(line);
        if t.is_empty() {
            continue;
        }
        ev.push(Event {
            typ: t[0].clone(),
            a: at(&t, 1),
            b: at(&t, 2),
            c: at(&t, 3),
        });
    }
    ev
}

impl Scene {
    /// Extracts the numeric theme tokens.
    pub fn metrics(&self) -> Metrics {
        let get = |k: &str, def: i32| -> i32 {
            match self.theme.get(k) {
                Some(v) => v.trim().parse().unwrap_or(def),
                None => def,
            }
        };
        Metrics {
            title_h: get("titleH", 40),
            tab_h: get("tabH", 32),
            panel_h: get("panelH", 28),
            status_h: get("statusH", 24),
            split_w: get("splitW", 6),
            btn_w: get("btnW", 46),
            radius: get("radius", 8),
        }
    }
}

fn clamp(v: i32, a: i32, b: i32) -> i32 {
    if v < a {
        a
    } else if v > b {
        b
    } else {
        v
    }
}

/// Integer floor division (Rust truncates toward zero).
fn floor_div(a: i32, b: i32) -> i32 {
    let q = a / b;
    if a % b != 0 && (a < 0) != (b < 0) {
        q - 1
    } else {
        q
    }
}

fn push(out: &mut Layout, id: String, role: &str, x: i32, y: i32, w: i32, h: i32) {
    out.rects.push(Rect {
        id,
        role: role.to_string(),
        x,
        y,
        w,
        h,
    });
}

/// Emits the rectangles of section 4 in normative order.
pub fn layout(sc: &Scene, ratios: Option<&HashMap<String, i32>>) -> Layout {
    let m = sc.metrics();
    let mut out = Layout {
        rects: Vec::new(),
        splits: Vec::new(),
        m,
    };
    let (w, h) = (sc.w, sc.h);
    push(&mut out, "frame".into(), "frame", 0, 0, w, h);
    push(&mut out, "titlebar".into(), "titlebar", 0, 0, w, m.title_h);
    let bw = m.btn_w;
    push(&mut out, "button.min".into(), "button", w - 3 * bw, 0, bw, m.title_h);
    push(&mut out, "button.max".into(), "button", w - 2 * bw, 0, bw, m.title_h);
    push(&mut out, "button.close".into(), "button", w - bw, 0, bw, m.title_h);
    push(&mut out, "tabstrip".into(), "tabstrip", 0, m.title_h, w, m.tab_h);

    let mut tx = 8;
    for (i, label) in sc.tabs.iter().enumerate() {
        let mut tw = clamp(60 + 7 * label.chars().count() as i32, 120, 220);
        if tx + tw > w - 8 {
            tw = (w - 8 - tx).max(0);
        }
        let ty = m.title_h;
        push(&mut out, format!("tab.{}", i), "tab", tx, ty, tw, m.tab_h);
        push(
            &mut out,
            format!("tabclose.{}", i),
            "tabclose",
            tx + tw - 24,
            ty + floor_div(m.tab_h - 16, 2),
            16,
            16,
        );
        tx += tw + 2;
    }

    push(&mut out, "statusbar".into(), "statusbar", 0, h - m.status_h, w, m.status_h);
    let dy = m.title_h + m.tab_h;
    let dh = h - dy - m.status_h;
    push(&mut out, "docarea".into(), "docarea", 0, dy, w, dh);

    if let Some(root) = sc.dock {
        walk(sc, m, root, Rect { id: String::new(), role: String::new(), x: 0, y: dy, w, h: dh }, ratios, &mut out);
    }

    if sc.menu_open != 0 {
        let (mh, mw) = (32, 200);
        push(
            &mut out,
            "menu".into(),
            "menu",
            8,
            m.title_h,
            mw,
            mh * sc.menu_items.len() as i32,
        );
        for i in 0..sc.menu_items.len() {
            push(
                &mut out,
                format!("menu.{}", i),
                "menuitem",
                8,
                m.title_h + i as i32 * mh,
                mw,
                mh,
            );
        }
    }
    out
}

fn walk(
    sc: &Scene,
    m: Metrics,
    idx: usize,
    r: Rect,
    ratios: Option<&HashMap<String, i32>>,
    out: &mut Layout,
) {
    let node = &sc.dock_nodes[idx];
    if node.kind == "panel" {
        push(out, format!("panel.{}", node.name), "panel", r.x, r.y, r.w, r.h);
        push(
            out,
            format!("panelheader.{}", node.name),
            "panelheader",
            r.x,
            r.y,
            r.w,
            m.panel_h,
        );
        return;
    }
    let horiz = node.axis == "h";
    let size = if horiz { r.w } else { r.h };
    let avail = size - m.split_w;
    let mut ratio = node.ratio;
    if let Some(map) = ratios {
        if let Some(v) = map.get(&(out.splits.len() + 1).to_string()) {
            ratio = *v;
        }
    }
    let mut a = floor_div(avail * ratio + 500, 1000);
    let lo = MIN_CHILD.min(avail);
    let hi = avail - MIN_CHILD.min(avail);
    a = clamp(a, lo, hi);
    let (a_rect, s_rect, b_rect) = if horiz {
        (
            Rect { id: String::new(), role: String::new(), x: r.x, y: r.y, w: a, h: r.h },
            Rect { id: String::new(), role: String::new(), x: r.x + a, y: r.y, w: m.split_w, h: r.h },
            Rect { id: String::new(), role: String::new(), x: r.x + a + m.split_w, y: r.y, w: avail - a, h: r.h },
        )
    } else {
        (
            Rect { id: String::new(), role: String::new(), x: r.x, y: r.y, w: r.w, h: a },
            Rect { id: String::new(), role: String::new(), x: r.x, y: r.y + a, w: r.w, h: m.split_w },
            Rect { id: String::new(), role: String::new(), x: r.x, y: r.y + a + m.split_w, w: r.w, h: avail - a },
        )
    };
    let sid = (out.splits.len() + 1).to_string();
    out.splits.push(Split {
        id: sid.clone(),
        axis: node.axis.clone(),
        ratio,
        rect: r,
        srect: s_rect.clone(),
        avail,
    });
    walk(sc, m, node.children[0], a_rect, ratios, out);
    push(out, format!("splitter.{}", sid), "splitter", s_rect.x, s_rect.y, s_rect.w, s_rect.h);
    walk(sc, m, node.children[1], b_rect, ratios, out);
}

fn inside(r: &Rect, x: i32, y: i32) -> bool {
    x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h
}

/// Returns the first matching token in normative priority order.
pub fn hit_test(sc: &Scene, l: &Layout, x: i32, y: i32, state: &str, menu_open: i32) -> String {
    let find = |id: &str| -> Option<&Rect> { l.rects.iter().find(|r| r.id == id) };
    if menu_open != 0 {
        if let Some(menu) = find("menu") {
            if inside(menu, x, y) {
                for i in 0..sc.menu_items.len() {
                    let id = format!("menu.{}", i);
                    if let Some(it) = find(&id) {
                        if inside(it, x, y) {
                            return id;
                        }
                    }
                }
                return "menu".to_string();
            }
        }
    }
    if state == "normal" && x >= 0 && x < sc.w && y >= 0 && y < sc.h {
        let e = RESIZE;
        let (lft, rgt) = (x < e, x >= sc.w - e);
        let (top, bot) = (y < e, y >= sc.h - e);
        if top && lft {
            return "resize.nw".into();
        }
        if top && rgt {
            return "resize.ne".into();
        }
        if bot && lft {
            return "resize.sw".into();
        }
        if bot && rgt {
            return "resize.se".into();
        }
        if top {
            return "resize.n".into();
        }
        if bot {
            return "resize.s".into();
        }
        if lft {
            return "resize.w".into();
        }
        if rgt {
            return "resize.e".into();
        }
    }
    for id in ["button.close", "button.max", "button.min"] {
        if let Some(r) = find(id) {
            if inside(r, x, y) {
                return id.to_string();
            }
        }
    }
    for i in 0..sc.tabs.len() {
        if let Some(c) = find(&format!("tabclose.{}", i)) {
            if inside(c, x, y) {
                return format!("tabclose.{}", i);
            }
        }
        if let Some(t) = find(&format!("tab.{}", i)) {
            if inside(t, x, y) {
                return format!("tab.{}", i);
            }
        }
    }
    for s in &l.splits {
        if inside(&s.srect, x, y) {
            return format!("splitter.{}", s.id);
        }
    }
    for r in &l.rects {
        if r.role == "panelheader" && inside(r, x, y) {
            return format!("panelheader.{}", &r.id[12..]);
        }
    }
    if let Some(ts) = find("tabstrip") {
        if inside(ts, x, y) {
            return "tabstrip".into();
        }
    }
    if let Some(tb) = find("titlebar") {
        if inside(tb, x, y) {
            return "caption".into();
        }
    }
    if let Some(sb) = find("statusbar") {
        if inside(sb, x, y) {
            return "statusbar".into();
        }
    }
    if x >= 0 && y >= 0 && x < sc.w && y < sc.h {
        return "client".into();
    }
    "outside".into()
}

/// Interaction state after all events.
#[derive(Clone, Debug)]
pub struct RunState {
    pub active: i32,
    pub state: String,
    pub active_tab: i32,
    pub menu: i32,
}

/// Canonical result of a scene plus its events.
pub struct RunResult {
    pub lines: Vec<String>,
    pub state: RunState,
    pub ratios: HashMap<String, i32>,
    pub ops: Vec<String>,
    pub layout: Layout,
}

struct DragState {
    mode: String,
    edge: String,
    sid: String,
    last_x: i32,
    last_y: i32,
    snapped: bool,
}

/// Executes the interaction state machine of section 6.
pub fn run(sc: &Scene, events: &[Event]) -> RunResult {
    let mut work = sc.clone();
    let l0 = layout(&work, None);
    let hits: Vec<String> = sc
        .hits
        .iter()
        .map(|h| hit_test(&work, &l0, h.x, h.y, &work.state, work.menu_open))
        .collect();

    let mut st = RunState {
        active: sc.active,
        state: sc.state.clone(),
        active_tab: sc.active_tab,
        menu: sc.menu_open,
    };
    let mut ratios: HashMap<String, i32> = HashMap::new();
    for s in &l0.splits {
        ratios.insert(s.id.clone(), s.ratio);
    }
    let mut ops: Vec<String> = Vec::new();
    let mut drag: Option<DragState> = None;
    let mut hover = String::new();
    let mut has_hover = false;
    let w = sc.w;

    for e in events {
        let x = atoi(&e.a);
        let y = atoi(&e.b);
        match e.typ.as_str() {
            "down" => {
                let mut tok = hit_test(&work, &layout(&work, Some(&ratios)), x, y, &st.state, st.menu);
                if st.active == 0 {
                    st.active = 1;
                    ops.push("activate".into());
                }
                if st.menu != 0 && !tok.starts_with("menu") {
                    st.menu = 0;
                    ops.push("menu.close".into());
                    tok = hit_test(&work, &layout(&work, Some(&ratios)), x, y, &st.state, st.menu);
                }
                if tok == "caption" || tok == "tabstrip" {
                    drag = Some(DragState {
                        mode: "move".into(),
                        edge: String::new(),
                        sid: String::new(),
                        last_x: x,
                        last_y: y,
                        snapped: false,
                    });
                    ops.push("drag.start move".into());
                } else if let Some(edge) = tok.strip_prefix("resize.") {
                    drag = Some(DragState {
                        mode: "resize".into(),
                        edge: edge.to_string(),
                        sid: String::new(),
                        last_x: x,
                        last_y: y,
                        snapped: false,
                    });
                    ops.push(format!("resize.start {}", edge));
                } else if tok == "button.min" {
                    st.state = "minimized".into();
                    ops.push("minimize".into());
                } else if tok == "button.max" {
                    if st.state == "maximized" {
                        st.state = "normal".into();
                        ops.push("restore".into());
                    } else {
                        st.state = "maximized".into();
                        ops.push("maximize".into());
                    }
                } else if tok == "button.close" {
                    ops.push("close".into());
                } else if let Some(rest) = tok.strip_prefix("tabclose.") {
                    let i = atoi(rest);
                    ops.push(format!("close-tab {}", i));
                    if i >= 0 && (i as usize) < work.tabs.len() {
                        work.tabs.remove(i as usize);
                    }
                    let last = (work.tabs.len() as i32 - 1).max(0);
                    st.active_tab = clamp(st.active_tab, 0, last);
                    if work.tabs.is_empty() {
                        ops.push("close".into());
                    }
                } else if let Some(rest) = tok.strip_prefix("tab.") {
                    st.active_tab = atoi(rest);
                    ops.push(format!("activate-tab {}", st.active_tab));
                } else if let Some(rest) = tok.strip_prefix("splitter.") {
                    let sid = rest.to_string();
                    drag = Some(DragState {
                        mode: "splitter".into(),
                        edge: String::new(),
                        sid: sid.clone(),
                        last_x: x,
                        last_y: y,
                        snapped: false,
                    });
                    ops.push(format!("splitter.start {}", sid));
                } else if let Some(rest) = tok.strip_prefix("panelheader.") {
                    ops.push(format!("panel.drag {}", rest));
                } else if let Some(rest) = tok.strip_prefix("menu.") {
                    ops.push(format!("menu.command {}", rest));
                    st.menu = 0;
                }
            }
            "move" => {
                if let Some(d) = drag.as_mut() {
                    if d.mode == "move" {
                        let (dx, dy) = (x - d.last_x, y - d.last_y);
                        d.last_x = x;
                        d.last_y = y;
                        ops.push(format!("window.move {} {}", dx, dy));
                        if !d.snapped {
                            if y <= 6 {
                                ops.push("snap.top".into());
                                d.snapped = true;
                            } else if x <= 6 {
                                ops.push("snap.left".into());
                                d.snapped = true;
                            } else if x >= w - 6 {
                                ops.push("snap.right".into());
                                d.snapped = true;
                            }
                        }
                    } else if d.mode == "resize" {
                        let (dx, dy) = (x - d.last_x, y - d.last_y);
                        d.last_x = x;
                        d.last_y = y;
                        ops.push(format!("resize {} {} {}", d.edge, dx, dy));
                    } else if d.mode == "splitter" {
                        let lc = layout(&work, Some(&ratios));
                        if let Some(sp) = lc.splits.iter().find(|s| s.id == d.sid) {
                            let pos = if sp.axis == "h" { x - sp.rect.x } else { y - sp.rect.y };
                            let ratio = clamp(
                                floor_div(1000 * pos + floor_div(sp.avail, 2), sp.avail),
                                200,
                                800,
                            );
                            ratios.insert(d.sid.clone(), ratio);
                            ops.push(format!("splitter {} {}", d.sid, ratio));
                        }
                    } else {
                        let tok = hit_test(&work, &layout(&work, Some(&ratios)), x, y, &st.state, st.menu);
                        if !has_hover || tok != hover {
                            hover = tok.clone();
                            has_hover = true;
                            ops.push(format!("hover {}", tok));
                        }
                    }
                } else {
                    let tok = hit_test(&work, &layout(&work, Some(&ratios)), x, y, &st.state, st.menu);
                    if !has_hover || tok != hover {
                        hover = tok.clone();
                        has_hover = true;
                        ops.push(format!("hover {}", tok));
                    }
                }
            }
            "up" => {
                if let Some(d) = drag.take() {
                    let name = if d.mode == "move" { "drag".to_string() } else { d.mode };
                    ops.push(format!("{}.end", name));
                }
            }
            "dbl" => {
                let tok = hit_test(&work, &layout(&work, Some(&ratios)), x, y, &st.state, st.menu);
                if tok == "caption" || tok == "tabstrip" {
                    if st.state == "maximized" {
                        st.state = "normal".into();
                        ops.push("restore".into());
                    } else {
                        st.state = "maximized".into();
                        ops.push("maximize".into());
                    }
                }
            }
            "key" => {
                if e.a == "Escape" && st.menu != 0 {
                    st.menu = 0;
                    ops.push("menu.close".into());
                } else if e.a == "F11" {
                    if st.state == "maximized" {
                        st.state = "normal".into();
                        ops.push("restore".into());
                    } else {
                        st.state = "maximized".into();
                        ops.push("maximize".into());
                    }
                }
            }
            _ => {}
        }
    }

    let l = layout(&work, Some(&ratios));
    let mut lines: Vec<String> = Vec::new();
    for r in &l.rects {
        lines.push(format!(
            "L {} {} {} {} {} {}",
            r.id, r.role, r.x, r.y, r.w, r.h
        ));
    }
    for (i, h) in sc.hits.iter().enumerate() {
        lines.push(format!("H {} {} {}", h.x, h.y, hits[i]));
    }
    for o in &ops {
        lines.push(format!("O {}", o));
    }
    let rat = if l.splits.is_empty() {
        "-".to_string()
    } else {
        l.splits
            .iter()
            .map(|s| format!("{}:{}", s.id, ratios.get(&s.id).copied().unwrap_or(0)))
            .collect::<Vec<_>>()
            .join(";")
    };
    lines.push(format!(
        "S active={} state={} tab={} menu={} ratios={}",
        if st.active != 0 { 1 } else { 0 },
        st.state,
        st.active_tab,
        st.menu,
        rat
    ));
    RunResult {
        lines,
        state: st,
        ratios,
        ops,
        layout: l,
    }
}

/// Renders the byte-exact canonical output of section 8.
pub fn canonical(sc: &Scene, events: &[Event], lang: &str) -> String {
    let res = run(sc, events);
    let mut out = String::new();
    out.push_str(SPEC);
    out.push(' ');
    out.push_str(lang);
    out.push('\n');
    for l in &res.lines {
        out.push_str(l);
        out.push('\n');
    }
    out.push_str("END\n");
    out
}
