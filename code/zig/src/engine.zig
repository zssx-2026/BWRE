//! BWRE/1 engine: deterministic integer layout, hit-testing and the
//! interaction state machine for Adobe-style self-rendered windows.
//!
//! All ratios are integer permille (0.72 -> 720); no floating point is used.

const std = @import("std");

pub const spec_version = "BWRE/1";
const min_child: i32 = 120;
const resize_edge: i32 = 6;

/// One emitted layout rectangle.
pub const Rect = struct {
    id: []const u8,
    role: []const u8,
    x: i32,
    y: i32,
    w: i32,
    h: i32,
};

/// One split node recorded while laying out (id = emission order).
pub const Split = struct {
    id: []const u8,
    axis: u8,
    ratio: i32,
    rect: Rect,
    srect: Rect,
    avail: i32,
};

/// Numeric theme tokens used by layout.
pub const Metrics = struct {
    title_h: i32,
    tab_h: i32,
    panel_h: i32,
    status_h: i32,
    split_w: i32,
    btn_w: i32,
    radius: i32,
};

pub const DockKind = enum { panel, split };

/// One node of the dock tree; children are indices into Scene.dock_nodes.
pub const DockNode = struct {
    kind: DockKind,
    name: []const u8,
    axis: u8,
    ratio: i32,
    children: std.ArrayList(usize),
};

pub const Hit = struct { x: i32, y: i32 };

/// A parsed .scene file.
pub const Scene = struct {
    id: []const u8,
    w: i32,
    h: i32,
    dpi: i32,
    state: []const u8,
    active: i32,
    title: []const u8,
    theme: std.StringHashMap([]const u8),
    dock: ?usize,
    dock_nodes: std.ArrayList(DockNode),
    tabs: std.ArrayList([]const u8),
    active_tab: i32,
    menu_open: i32,
    menu_items: std.ArrayList([]const u8),
    hits: std.ArrayList(Hit),

    pub fn init(alloc: std.mem.Allocator) !Scene {
        var sc = Scene{
            .id = "scene",
            .w = 800,
            .h = 600,
            .dpi = 1,
            .state = "normal",
            .active = 1,
            .title = "BWRE",
            .theme = std.StringHashMap([]const u8).init(alloc),
            .dock = null,
            .dock_nodes = std.ArrayList(DockNode).init(alloc),
            .tabs = std.ArrayList([]const u8).init(alloc),
            .active_tab = 0,
            .menu_open = 0,
            .menu_items = std.ArrayList([]const u8).init(alloc),
            .hits = std.ArrayList(Hit).init(alloc),
        };
        try sc.theme.put("bg", "#1b1b1b");
        try sc.theme.put("chrome", "#2b2b2b");
        try sc.theme.put("border", "#0e0e0e");
        try sc.theme.put("text", "#d6d6d6");
        try sc.theme.put("accent", "#2d7ff9");
        try sc.theme.put("panel", "#232323");
        try sc.theme.put("panelHeader", "#2f2f2f");
        try sc.theme.put("tabActive", "#3a3a3a");
        try sc.theme.put("tabIdle", "#262626");
        try sc.theme.put("btnHover", "#3f3f3f");
        try sc.theme.put("radius", "8");
        try sc.theme.put("titleH", "40");
        try sc.theme.put("tabH", "32");
        try sc.theme.put("panelH", "28");
        try sc.theme.put("statusH", "24");
        try sc.theme.put("splitW", "6");
        try sc.theme.put("btnW", "46");
        return sc;
    }

    /// Shallow-copies scalar state and deep-copies the mutable lists.
    pub fn clone(self: *const Scene, alloc: std.mem.Allocator) !Scene {
        var s = try Scene.init(alloc);
        s.id = self.id;
        s.w = self.w;
        s.h = self.h;
        s.dpi = self.dpi;
        s.state = self.state;
        s.active = self.active;
        s.title = self.title;
        var it = self.theme.iterator();
        while (it.next()) |e| try s.theme.put(e.key_ptr.*, e.value_ptr.*);
        s.dock = self.dock;
        for (self.dock_nodes.items) |n| {
            var c = DockNode{
                .kind = n.kind,
                .name = n.name,
                .axis = n.axis,
                .ratio = n.ratio,
                .children = std.ArrayList(usize).init(alloc),
            };
            try c.children.appendSlice(n.children.items);
            try s.dock_nodes.append(c);
        }
        try s.tabs.appendSlice(self.tabs.items);
        s.active_tab = self.active_tab;
        s.menu_open = self.menu_open;
        try s.menu_items.appendSlice(self.menu_items.items);
        try s.hits.appendSlice(self.hits.items);
        return s;
    }
};

/// One parsed .events line.
pub const Event = struct {
    typ: []const u8,
    a: []const u8,
    b: []const u8,
    c: []const u8,
};

/// Result of laying a scene out.
pub const Layout = struct {
    rects: std.ArrayList(Rect),
    splits: std.ArrayList(Split),
    m: Metrics,
};

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\r' or c == '\n' or c == 0x0b or c == 0x0c;
}

/// Splits one line into tokens; a double-quoted token may contain spaces and
/// uses backslash to escape the next character.
pub fn tokenize(alloc: std.mem.Allocator, line: []const u8) !std.ArrayList([]const u8) {
    var out = std.ArrayList([]const u8).init(alloc);
    var i: usize = 0;
    const n = line.len;
    while (i < n) {
        while (i < n and isSpace(line[i])) i += 1;
        if (i >= n) break;
        if (line[i] == '"') {
            i += 1;
            var buf = std.ArrayList(u8).init(alloc);
            while (i < n and line[i] != '"') {
                if (line[i] == '\\' and i + 1 < n) i += 1;
                try buf.append(line[i]);
                i += 1;
            }
            i += 1;
            try out.append(try buf.toOwnedSlice());
        } else {
            const start = i;
            while (i < n and !isSpace(line[i])) i += 1;
            try out.append(try alloc.dupe(u8, line[start..i]));
        }
    }
    return out;
}

/// Parses a decimal ratio string into integer permille without floats.
pub fn permille(s: []const u8) i32 {
    const t = std.mem.trim(u8, s, " \t\r\n");
    var neg = false;
    var body = t;
    if (body.len > 0 and body[0] == '-') {
        neg = true;
        body = body[1..];
    }
    const dot = std.mem.indexOfScalar(u8, body, '.');
    var ip = if (dot) |d| body[0..d] else body;
    var fp = if (dot) |d| body[d + 1 ..] else body[0..0];
    if (ip.len == 0) ip = "0";
    var fbuf: [3]u8 = .{ '0', '0', '0' };
    var k: usize = 0;
    while (k < 3) : (k += 1) {
        fbuf[k] = if (k < fp.len) fp[k] else '0';
    }
    fp = fbuf[0..3];
    const a = std.fmt.parseInt(i32, ip, 10) catch 0;
    const b = std.fmt.parseInt(i32, fp, 10) catch 0;
    const v = a * 1000 + b;
    return if (neg) -v else v;
}

fn atoi(s: []const u8) i32 {
    return std.fmt.parseInt(i32, std.mem.trim(u8, s, " \t\r\n"), 10) catch 0;
}

fn at(t: []const []const u8, i: usize) []const u8 {
    return if (i < t.len) t[i] else "";
}

/// Parses the .scene grammar.
pub fn parseScene(alloc: std.mem.Allocator, text: []const u8) !Scene {
    var sc = try Scene.init(alloc);
    var stack = std.ArrayList(usize).init(alloc);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const t = try tokenize(alloc, line);
        if (t.items.len == 0) continue;
        const head = t.items[0];
        if (std.mem.eql(u8, head, "scene")) {
            if (t.items.len > 1) sc.id = t.items[1];
            if (t.items.len > 2) sc.w = atoi(t.items[2]);
            if (t.items.len > 3) sc.h = atoi(t.items[3]);
            if (t.items.len > 4) sc.dpi = atoi(t.items[4]);
            if (t.items.len > 5) sc.state = t.items[5];
            if (t.items.len > 6) sc.active = atoi(t.items[6]);
            if (t.items.len > 7) sc.title = t.items[7];
        } else if (std.mem.eql(u8, head, "theme")) {
            var i: usize = 1;
            while (i < t.items.len) : (i += 1) {
                const kv = t.items[i];
                const p = std.mem.indexOfScalar(u8, kv, '=');
                if (p) |q| {
                    if (q > 0) try sc.theme.put(kv[0..q], kv[q + 1 ..]);
                }
            }
        } else if (std.mem.eql(u8, head, "dock")) {
            const depth = atoi(at(t.items, 1));
            if (depth < 0) return error.BadDockDepth;
            const d: usize = @intCast(depth);
            var node: DockNode = undefined;
            if (std.mem.eql(u8, at(t.items, 2), "panel")) {
                node = .{
                    .kind = .panel,
                    .name = at(t.items, 3),
                    .axis = 0,
                    .ratio = 0,
                    .children = std.ArrayList(usize).init(alloc),
                };
            } else {
                node = .{
                    .kind = .split,
                    .name = "",
                    .axis = at(t.items, 2)[0],
                    .ratio = permille(at(t.items, 3)),
                    .children = std.ArrayList(usize).init(alloc),
                };
            }
            const idx = sc.dock_nodes.items.len;
            try sc.dock_nodes.append(node);
            if (d == 0) {
                sc.dock = idx;
            } else {
                if (d > stack.items.len) return error.BadParentDepth;
                const pi = stack.items[d - 1];
                if (sc.dock_nodes.items[pi].kind != .split) return error.BadParentDepth;
                try sc.dock_nodes.items[pi].children.append(idx);
            }
            if (d < stack.items.len) stack.shrinkRetainingCapacity(d);
            try stack.append(idx);
        } else if (std.mem.eql(u8, head, "tabs")) {
            sc.tabs.clearRetainingCapacity();
            var i: usize = 2;
            while (i < t.items.len) : (i += 1) try sc.tabs.append(t.items[i]);
        } else if (std.mem.eql(u8, head, "active")) {
            sc.active_tab = atoi(at(t.items, 1));
        } else if (std.mem.eql(u8, head, "menu")) {
            sc.menu_open = atoi(at(t.items, 1));
            sc.menu_items.clearRetainingCapacity();
            var i: usize = 3;
            while (i < t.items.len) : (i += 1) try sc.menu_items.append(t.items[i]);
        } else if (std.mem.eql(u8, head, "hits")) {
            sc.hits.clearRetainingCapacity();
        } else if (std.mem.eql(u8, head, "hit")) {
            try sc.hits.append(.{ .x = atoi(at(t.items, 1)), .y = atoi(at(t.items, 2)) });
        }
    }
    return sc;
}

/// Parses the .events grammar.
pub fn parseEvents(alloc: std.mem.Allocator, text: []const u8) !std.ArrayList(Event) {
    var out = std.ArrayList(Event).init(alloc);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const t = try tokenize(alloc, line);
        if (t.items.len == 0) continue;
        try out.append(.{
            .typ = t.items[0],
            .a = at(t.items, 1),
            .b = at(t.items, 2),
            .c = at(t.items, 3),
        });
    }
    return out;
}

fn themeInt(sc: *const Scene, key: []const u8, def: i32) i32 {
    if (sc.theme.get(key)) |v| {
        return std.fmt.parseInt(i32, std.mem.trim(u8, v, " \t\r\n"), 10) catch def;
    }
    return def;
}

/// Extracts the numeric theme tokens.
pub fn metrics(sc: *const Scene) Metrics {
    return .{
        .title_h = themeInt(sc, "titleH", 40),
        .tab_h = themeInt(sc, "tabH", 32),
        .panel_h = themeInt(sc, "panelH", 28),
        .status_h = themeInt(sc, "statusH", 24),
        .split_w = themeInt(sc, "splitW", 6),
        .btn_w = themeInt(sc, "btnW", 46),
        .radius = themeInt(sc, "radius", 8),
    };
}

fn clampInt(v: i32, a: i32, b: i32) i32 {
    if (v < a) return a;
    if (v > b) return b;
    return v;
}

fn push(out: *Layout, id: []const u8, role: []const u8, x: i32, y: i32, w: i32, h: i32) !void {
    try out.rects.append(.{ .id = id, .role = role, .x = x, .y = y, .w = w, .h = h });
}

fn walk(
    alloc: std.mem.Allocator,
    sc: *const Scene,
    m: Metrics,
    idx: usize,
    rx: i32,
    ry: i32,
    rw: i32,
    rh: i32,
    ratios: ?*const std.StringHashMap(i32),
    out: *Layout,
) !void {
    const node = sc.dock_nodes.items[idx];
    if (node.kind == .panel) {
        try push(out, try std.fmt.allocPrint(alloc, "panel.{s}", .{node.name}), "panel", rx, ry, rw, rh);
        try push(out, try std.fmt.allocPrint(alloc, "panelheader.{s}", .{node.name}), "panelheader", rx, ry, rw, m.panel_h);
        return;
    }
    const horiz = node.axis == 'h';
    const size: i32 = if (horiz) rw else rh;
    const avail = size - m.split_w;
    var ratio = node.ratio;
    if (ratios) |map| {
        const sid = try std.fmt.allocPrint(alloc, "{}", .{out.splits.items.len + 1});
        if (map.get(sid)) |v| ratio = v;
    }
    const lo = @min(min_child, avail);
    var a = @divFloor(avail * ratio + 500, 1000);
    a = clampInt(a, lo, avail - lo);
    const sid = try std.fmt.allocPrint(alloc, "{}", .{out.splits.items.len + 1});
    const srect: Rect = if (horiz)
        .{ .id = "", .role = "", .x = rx + a, .y = ry, .w = m.split_w, .h = rh }
    else
        .{ .id = "", .role = "", .x = rx, .y = ry + a, .w = rw, .h = m.split_w };
    try out.splits.append(.{
        .id = sid,
        .axis = node.axis,
        .ratio = ratio,
        .rect = .{ .id = "", .role = "", .x = rx, .y = ry, .w = rw, .h = rh },
        .srect = srect,
        .avail = avail,
    });
    const first = node.children.items[0];
    const second = node.children.items[1];
    if (horiz) {
        try walk(alloc, sc, m, first, rx, ry, a, rh, ratios, out);
        try push(out, try std.fmt.allocPrint(alloc, "splitter.{s}", .{sid}), "splitter", srect.x, srect.y, srect.w, srect.h);
        try walk(alloc, sc, m, second, rx + a + m.split_w, ry, avail - a, rh, ratios, out);
    } else {
        try walk(alloc, sc, m, first, rx, ry, rw, a, ratios, out);
        try push(out, try std.fmt.allocPrint(alloc, "splitter.{s}", .{sid}), "splitter", srect.x, srect.y, srect.w, srect.h);
        try walk(alloc, sc, m, second, rx, ry + a + m.split_w, rw, avail - a, ratios, out);
    }
}

/// Emits the rectangles of section 4 in normative order.
pub fn layout(alloc: std.mem.Allocator, sc: *const Scene, ratios: ?*const std.StringHashMap(i32)) !Layout {
    const m = metrics(sc);
    var out = Layout{
        .rects = std.ArrayList(Rect).init(alloc),
        .splits = std.ArrayList(Split).init(alloc),
        .m = m,
    };
    const w = sc.w;
    const h = sc.h;
    try push(&out, "frame", "frame", 0, 0, w, h);
    try push(&out, "titlebar", "titlebar", 0, 0, w, m.title_h);
    const bw = m.btn_w;
    try push(&out, "button.min", "button", w - 3 * bw, 0, bw, m.title_h);
    try push(&out, "button.max", "button", w - 2 * bw, 0, bw, m.title_h);
    try push(&out, "button.close", "button", w - bw, 0, bw, m.title_h);
    try push(&out, "tabstrip", "tabstrip", 0, m.title_h, w, m.tab_h);

    var tx: i32 = 8;
    for (sc.tabs.items, 0..) |label, i| {
        var tw = clampInt(60 + 7 * @as(i32, @intCast(label.len)), 120, 220);
        if (tx + tw > w - 8) tw = @max(0, w - 8 - tx);
        const ty = m.title_h;
        try push(&out, try std.fmt.allocPrint(alloc, "tab.{}", .{i}), "tab", tx, ty, tw, m.tab_h);
        try push(
            &out,
            try std.fmt.allocPrint(alloc, "tabclose.{}", .{i}),
            "tabclose",
            tx + tw - 24,
            ty + @divFloor(m.tab_h - 16, 2),
            16,
            16,
        );
        tx += tw + 2;
    }

    try push(&out, "statusbar", "statusbar", 0, h - m.status_h, w, m.status_h);
    const dy = m.title_h + m.tab_h;
    const dh = h - dy - m.status_h;
    try push(&out, "docarea", "docarea", 0, dy, w, dh);

    if (sc.dock) |root| {
        try walk(alloc, sc, m, root, 0, dy, w, dh, ratios, &out);
    }

    if (sc.menu_open != 0) {
        const mh: i32 = 32;
        const mw: i32 = 200;
        try push(&out, "menu", "menu", 8, m.title_h, mw, mh * @as(i32, @intCast(sc.menu_items.items.len)));
        for (sc.menu_items.items, 0..) |_, i| {
            try push(&out, try std.fmt.allocPrint(alloc, "menu.{}", .{i}), "menuitem", 8, m.title_h + @as(i32, @intCast(i)) * mh, mw, mh);
        }
    }
    return out;
}

fn inside(r: Rect, x: i32, y: i32) bool {
    return x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h;
}

fn findRect(l: *const Layout, id: []const u8) ?Rect {
    for (l.rects.items) |r| {
        if (std.mem.eql(u8, r.id, id)) return r;
    }
    return null;
}

/// Returns the first matching token in normative priority order.
pub fn hitTest(
    alloc: std.mem.Allocator,
    sc: *const Scene,
    l: *const Layout,
    x: i32,
    y: i32,
    state: []const u8,
    menu_open: i32,
) ![]const u8 {
    if (menu_open != 0) {
        if (findRect(l, "menu")) |menu| {
            if (inside(menu, x, y)) {
                for (sc.menu_items.items, 0..) |_, i| {
                    const id = try std.fmt.allocPrint(alloc, "menu.{}", .{i});
                    if (findRect(l, id)) |it| {
                        if (inside(it, x, y)) return id;
                    }
                }
                return "menu";
            }
        }
    }
    if (std.mem.eql(u8, state, "normal") and x >= 0 and x < sc.w and y >= 0 and y < sc.h) {
        const e = resize_edge;
        const lft = x < e;
        const rgt = x >= sc.w - e;
        const top = y < e;
        const bot = y >= sc.h - e;
        if (top and lft) return "resize.nw";
        if (top and rgt) return "resize.ne";
        if (bot and lft) return "resize.sw";
        if (bot and rgt) return "resize.se";
        if (top) return "resize.n";
        if (bot) return "resize.s";
        if (lft) return "resize.w";
        if (rgt) return "resize.e";
    }
    const buttons = [_][]const u8{ "button.close", "button.max", "button.min" };
    for (buttons) |id| {
        if (findRect(l, id)) |r| {
            if (inside(r, x, y)) return id;
        }
    }
    for (sc.tabs.items, 0..) |_, i| {
        const cid = try std.fmt.allocPrint(alloc, "tabclose.{}", .{i});
        if (findRect(l, cid)) |c| {
            if (inside(c, x, y)) return cid;
        }
        const tid = try std.fmt.allocPrint(alloc, "tab.{}", .{i});
        if (findRect(l, tid)) |t| {
            if (inside(t, x, y)) return tid;
        }
    }
    for (l.splits.items) |s| {
        if (inside(s.srect, x, y)) return try std.fmt.allocPrint(alloc, "splitter.{s}", .{s.id});
    }
    for (l.rects.items) |r| {
        if (std.mem.eql(u8, r.role, "panelheader") and inside(r, x, y)) {
            return try std.fmt.allocPrint(alloc, "panelheader.{s}", .{r.id[12..]});
        }
    }
    if (findRect(l, "tabstrip")) |ts| {
        if (inside(ts, x, y)) return "tabstrip";
    }
    if (findRect(l, "titlebar")) |tb| {
        if (inside(tb, x, y)) return "caption";
    }
    if (findRect(l, "statusbar")) |sb| {
        if (inside(sb, x, y)) return "statusbar";
    }
    if (x >= 0 and y >= 0 and x < sc.w and y < sc.h) return "client";
    return "outside";
}

/// Interaction state after all events.
pub const RunState = struct {
    active: i32,
    state: []const u8,
    active_tab: i32,
    menu: i32,
};

/// Canonical result of a scene plus its events.
pub const RunResult = struct {
    lines: std.ArrayList([]const u8),
    state: RunState,
    ratios: std.StringHashMap(i32),
    ops: std.ArrayList([]const u8),
    layout: Layout,
};

const Drag = struct {
    mode: []const u8,
    edge: []const u8,
    sid: []const u8,
    last_x: i32,
    last_y: i32,
    snapped: bool,
};

/// Executes the interaction state machine of section 6.
pub fn run(alloc: std.mem.Allocator, sc: *const Scene, events: []const Event) !RunResult {
    var work = try sc.clone(alloc);
    const l0 = try layout(alloc, &work, null);
    var hits = std.ArrayList([]const u8).init(alloc);
    for (sc.hits.items) |h| {
        try hits.append(try hitTest(alloc, &work, &l0, h.x, h.y, work.state, work.menu_open));
    }

    var st = RunState{
        .active = sc.active,
        .state = sc.state,
        .active_tab = sc.active_tab,
        .menu = sc.menu_open,
    };
    var ratios = std.StringHashMap(i32).init(alloc);
    for (l0.splits.items) |s| try ratios.put(s.id, s.ratio);
    var ops = std.ArrayList([]const u8).init(alloc);
    var drag: ?Drag = null;
    var hover: []const u8 = "";
    var has_hover = false;
    const w = sc.w;

    for (events) |e| {
        const x = atoi(e.a);
        const y = atoi(e.b);
        if (std.mem.eql(u8, e.typ, "down")) {
            var lc = try layout(alloc, &work, &ratios);
            var tok = try hitTest(alloc, &work, &lc, x, y, st.state, st.menu);
            if (st.active == 0) {
                st.active = 1;
                try ops.append("activate");
            }
            if (st.menu != 0 and !std.mem.startsWith(u8, tok, "menu")) {
                st.menu = 0;
                try ops.append("menu.close");
                lc = try layout(alloc, &work, &ratios);
                tok = try hitTest(alloc, &work, &lc, x, y, st.state, st.menu);
            }
            if (std.mem.eql(u8, tok, "caption") or std.mem.eql(u8, tok, "tabstrip")) {
                drag = .{ .mode = "move", .edge = "", .sid = "", .last_x = x, .last_y = y, .snapped = false };
                try ops.append("drag.start move");
            } else if (std.mem.startsWith(u8, tok, "resize.")) {
                const edge = tok[7..];
                drag = .{ .mode = "resize", .edge = edge, .sid = "", .last_x = x, .last_y = y, .snapped = false };
                try ops.append(try std.fmt.allocPrint(alloc, "resize.start {s}", .{edge}));
            } else if (std.mem.eql(u8, tok, "button.min")) {
                st.state = "minimized";
                try ops.append("minimize");
            } else if (std.mem.eql(u8, tok, "button.max")) {
                if (std.mem.eql(u8, st.state, "maximized")) {
                    st.state = "normal";
                    try ops.append("restore");
                } else {
                    st.state = "maximized";
                    try ops.append("maximize");
                }
            } else if (std.mem.eql(u8, tok, "button.close")) {
                try ops.append("close");
            } else if (std.mem.startsWith(u8, tok, "tabclose.")) {
                const i = atoi(tok[9..]);
                try ops.append(try std.fmt.allocPrint(alloc, "close-tab {}", .{i}));
                if (i >= 0 and @as(usize, @intCast(i)) < work.tabs.items.len) {
                    _ = work.tabs.orderedRemove(@intCast(i));
                }
                const last: i32 = if (work.tabs.items.len == 0) 0 else @as(i32, @intCast(work.tabs.items.len)) - 1;
                st.active_tab = clampInt(st.active_tab, 0, last);
                if (work.tabs.items.len == 0) try ops.append("close");
            } else if (std.mem.startsWith(u8, tok, "tab.")) {
                st.active_tab = atoi(tok[4..]);
                try ops.append(try std.fmt.allocPrint(alloc, "activate-tab {}", .{st.active_tab}));
            } else if (std.mem.startsWith(u8, tok, "splitter.")) {
                const sid = tok[9..];
                drag = .{ .mode = "splitter", .edge = "", .sid = sid, .last_x = x, .last_y = y, .snapped = false };
                try ops.append(try std.fmt.allocPrint(alloc, "splitter.start {s}", .{sid}));
            } else if (std.mem.startsWith(u8, tok, "panelheader.")) {
                try ops.append(try std.fmt.allocPrint(alloc, "panel.drag {s}", .{tok[12..]}));
            } else if (std.mem.startsWith(u8, tok, "menu.")) {
                try ops.append(try std.fmt.allocPrint(alloc, "menu.command {s}", .{tok[5..]}));
                st.menu = 0;
            }
        } else if (std.mem.eql(u8, e.typ, "move")) {
            if (drag) |*d| {
                if (std.mem.eql(u8, d.mode, "move")) {
                    const dx = x - d.last_x;
                    const dy = y - d.last_y;
                    d.last_x = x;
                    d.last_y = y;
                    try ops.append(try std.fmt.allocPrint(alloc, "window.move {} {}", .{ dx, dy }));
                    if (!d.snapped) {
                        if (y <= 6) {
                            try ops.append("snap.top");
                            d.snapped = true;
                        } else if (x <= 6) {
                            try ops.append("snap.left");
                            d.snapped = true;
                        } else if (x >= w - 6) {
                            try ops.append("snap.right");
                            d.snapped = true;
                        }
                    }
                } else if (std.mem.eql(u8, d.mode, "resize")) {
                    const dx = x - d.last_x;
                    const dy = y - d.last_y;
                    d.last_x = x;
                    d.last_y = y;
                    try ops.append(try std.fmt.allocPrint(alloc, "resize {s} {} {}", .{ d.edge, dx, dy }));
                } else if (std.mem.eql(u8, d.mode, "splitter")) {
                    const lc = try layout(alloc, &work, &ratios);
                    for (lc.splits.items) |s| {
                        if (std.mem.eql(u8, s.id, d.sid)) {
                            const pos = if (s.axis == 'h') x - s.rect.x else y - s.rect.y;
                            const ratio = clampInt(@divFloor(1000 * pos + @divFloor(s.avail, 2), s.avail), 200, 800);
                            try ratios.put(d.sid, ratio);
                            try ops.append(try std.fmt.allocPrint(alloc, "splitter {s} {}", .{ d.sid, ratio }));
                            break;
                        }
                    }
                } else {
                    const lc = try layout(alloc, &work, &ratios);
                    const tok = try hitTest(alloc, &work, &lc, x, y, st.state, st.menu);
                    if (!has_hover or !std.mem.eql(u8, tok, hover)) {
                        hover = tok;
                        has_hover = true;
                        try ops.append(try std.fmt.allocPrint(alloc, "hover {s}", .{tok}));
                    }
                }
            } else {
                const lc = try layout(alloc, &work, &ratios);
                const tok = try hitTest(alloc, &work, &lc, x, y, st.state, st.menu);
                if (!has_hover or !std.mem.eql(u8, tok, hover)) {
                    hover = tok;
                    has_hover = true;
                    try ops.append(try std.fmt.allocPrint(alloc, "hover {s}", .{tok}));
                }
            }
        } else if (std.mem.eql(u8, e.typ, "up")) {
            if (drag) |d| {
                const name = if (std.mem.eql(u8, d.mode, "move")) "drag" else d.mode;
                drag = null;
                try ops.append(try std.fmt.allocPrint(alloc, "{s}.end", .{name}));
            }
        } else if (std.mem.eql(u8, e.typ, "dbl")) {
            const lc = try layout(alloc, &work, &ratios);
            const tok = try hitTest(alloc, &work, &lc, x, y, st.state, st.menu);
            if (std.mem.eql(u8, tok, "caption") or std.mem.eql(u8, tok, "tabstrip")) {
                if (std.mem.eql(u8, st.state, "maximized")) {
                    st.state = "normal";
                    try ops.append("restore");
                } else {
                    st.state = "maximized";
                    try ops.append("maximize");
                }
            }
        } else if (std.mem.eql(u8, e.typ, "key")) {
            if (std.mem.eql(u8, e.a, "Escape") and st.menu != 0) {
                st.menu = 0;
                try ops.append("menu.close");
            } else if (std.mem.eql(u8, e.a, "F11")) {
                if (std.mem.eql(u8, st.state, "maximized")) {
                    st.state = "normal";
                    try ops.append("restore");
                } else {
                    st.state = "maximized";
                    try ops.append("maximize");
                }
            }
        }
    }

    const l = try layout(alloc, &work, &ratios);
    var lines = std.ArrayList([]const u8).init(alloc);
    for (l.rects.items) |r| {
        try lines.append(try std.fmt.allocPrint(alloc, "L {s} {s} {} {} {} {}", .{ r.id, r.role, r.x, r.y, r.w, r.h }));
    }
    for (sc.hits.items, 0..) |h, i| {
        try lines.append(try std.fmt.allocPrint(alloc, "H {} {} {s}", .{ h.x, h.y, hits.items[i] }));
    }
    for (ops.items) |o| try lines.append(try std.fmt.allocPrint(alloc, "O {s}", .{o}));
    var rat = std.ArrayList(u8).init(alloc);
    if (l.splits.items.len == 0) {
        try rat.appendSlice("-");
    } else {
        for (l.splits.items, 0..) |s, i| {
            if (i > 0) try rat.append(';');
            const v = ratios.get(s.id) orelse 0;
            try rat.writer().print("{s}:{}", .{ s.id, v });
        }
    }
    try lines.append(try std.fmt.allocPrint(alloc, "S active={} state={s} tab={} menu={} ratios={s}", .{
        @as(i32, if (st.active != 0) 1 else 0),
        st.state,
        st.active_tab,
        st.menu,
        rat.items,
    }));
    return RunResult{
        .lines = lines,
        .state = st,
        .ratios = ratios,
        .ops = ops,
        .layout = l,
    };
}

/// Renders the byte-exact canonical output of section 8.
pub fn canonical(alloc: std.mem.Allocator, sc: *const Scene, events: []const Event, lang: []const u8) ![]u8 {
    const res = try run(alloc, sc, events);
    var buf = std.ArrayList(u8).init(alloc);
    try buf.appendSlice(spec_version);
    try buf.append(' ');
    try buf.appendSlice(lang);
    try buf.append('\n');
    for (res.lines.items) |line| {
        try buf.appendSlice(line);
        try buf.append('\n');
    }
    try buf.appendSlice("END\n");
    return buf.toOwnedSlice();
}
