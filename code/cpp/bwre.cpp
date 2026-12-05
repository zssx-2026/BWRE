// bwre.cpp — BWRE/1 engine implementation.
#include "bwre.hpp"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sstream>
#include <utility>

namespace bwre {

const char* const kSpec = "BWRE/1";

namespace {

int fdiv(int a, int b) {  // floor(a/b), b > 0
    int q = a / b;
    if ((a % b) != 0 && ((a < 0) != (b < 0))) q--;
    return q;
}

int clamp(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }

bool startsWith(const std::string& s, const char* p) {
    const size_t n = std::strlen(p);
    return s.size() >= n && s.compare(0, n, p) == 0;
}

std::string trim(const std::string& s) {
    size_t b = 0, e = s.size();
    while (b < e && static_cast<unsigned char>(s[b]) <= ' ') b++;
    while (e > b && static_cast<unsigned char>(s[e - 1]) <= ' ') e--;
    return s.substr(b, e - b);
}

// Whitespace separated tokens; "..." groups a token and \" is a literal quote.
std::vector<std::string> tokenize(const std::string& line) {
    std::vector<std::string> out;
    size_t i = 0;
    while (i < line.size()) {
        while (i < line.size() && static_cast<unsigned char>(line[i]) <= ' ') i++;
        if (i >= line.size()) break;
        std::string s;
        if (line[i] == '"') {
            i++;
            while (i < line.size() && line[i] != '"') {
                if (line[i] == '\\' && i + 1 < line.size()) i++;
                s.push_back(line[i++]);
            }
            if (i < line.size()) i++;
        } else {
            while (i < line.size() && static_cast<unsigned char>(line[i]) > ' ') s.push_back(line[i++]);
        }
        out.push_back(s);
    }
    return out;
}

// Tab labels are measured the way the reference does: UTF-16 code units.
int utf16Len(const std::string& s) {
    int n = 0;
    size_t i = 0;
    while (i < s.size()) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        unsigned cp;
        if (c < 0x80) { cp = c; i += 1; }
        else if ((c & 0xE0) == 0xC0 && i + 1 < s.size()) {
            cp = (static_cast<unsigned>(c & 0x1F) << 6) | (s[i + 1] & 0x3F);
            i += 2;
        } else if ((c & 0xF0) == 0xE0 && i + 2 < s.size()) {
            cp = (static_cast<unsigned>(c & 0x0F) << 12) |
                 (static_cast<unsigned>(s[i + 1] & 0x3F) << 6) | (s[i + 2] & 0x3F);
            i += 3;
        } else if ((c & 0xF8) == 0xF0 && i + 3 < s.size()) {
            cp = (static_cast<unsigned>(c & 0x07) << 18) |
                 (static_cast<unsigned>(s[i + 1] & 0x3F) << 12) |
                 (static_cast<unsigned>(s[i + 2] & 0x3F) << 6) | (s[i + 3] & 0x3F);
            i += 4;
        } else { cp = c; i += 1; }
        n += (cp > 0xFFFF) ? 2 : 1;
    }
    return n;
}

std::vector<std::string> splitLines(const std::string& text) {
    std::vector<std::string> out;
    size_t start = 0;
    while (start <= text.size()) {
        size_t nl = text.find('\n', start);
        std::string line = text.substr(start, nl == std::string::npos ? std::string::npos : nl - start);
        if (!line.empty() && line.back() == '\r') line.pop_back();
        out.push_back(line);
        if (nl == std::string::npos) break;
        start = nl + 1;
    }
    return out;
}

void push(Layout& L, const std::string& id, const std::string& role, int x, int y, int w, int h) {
    Rect r;
    r.id = id;
    r.role = role;
    r.x = x; r.y = y; r.w = w; r.h = h;
    L.rects.push_back(r);
}

void walk(Layout& L, const Scene& sc, int idx, const Rect& rect, const std::vector<int>& ratios) {
    const Node& nd = sc.nodes[static_cast<size_t>(idx)];
    if (nd.kind == 0) {
        push(L, "panel." + nd.name, "panel", rect.x, rect.y, rect.w, rect.h);
        push(L, "panelheader." + nd.name, "panelheader", rect.x, rect.y, rect.w, sc.panelH);
        return;
    }
    const bool horiz = nd.axis == 'h';
    const int avail = (horiz ? rect.w : rect.h) - sc.splitW;
    const int sid = static_cast<int>(L.splits.size()) + 1;
    int ratio = nd.ratio;
    if (static_cast<size_t>(sid) < ratios.size() && ratios[static_cast<size_t>(sid)] >= 0)
        ratio = ratios[static_cast<size_t>(sid)];
    int a = fdiv(avail * ratio + 500, 1000);
    const int minc = std::min(kMinChild, avail);
    a = clamp(a, minc, avail - minc);

    Rect aRect, sRect, bRect;
    if (horiz) {
        aRect = Rect{"", "", rect.x, rect.y, a, rect.h};
        sRect = Rect{"", "", rect.x + a, rect.y, sc.splitW, rect.h};
        bRect = Rect{"", "", rect.x + a + sc.splitW, rect.y, avail - a, rect.h};
    } else {
        aRect = Rect{"", "", rect.x, rect.y, rect.w, a};
        sRect = Rect{"", "", rect.x, rect.y + a, rect.w, sc.splitW};
        bRect = Rect{"", "", rect.x, rect.y + a + sc.splitW, rect.w, avail - a};
    }
    Split sp;
    sp.id = std::to_string(sid);
    sp.axis = nd.axis;
    sp.ratio = ratio;
    sp.rect = rect;
    sp.sRect = sRect;
    sp.avail = avail;
    L.splits.push_back(sp);

    walk(L, sc, nd.child[0], aRect, ratios);
    push(L, "splitter." + sp.id, "splitter", sRect.x, sRect.y, sRect.w, sRect.h);
    walk(L, sc, nd.child[1], bRect, ratios);
}

const Rect* findRect(const Layout& L, const std::string& id) {
    for (const Rect& r : L.rects)
        if (r.id == id) return &r;
    return nullptr;
}

const Split* findSplit(const Layout& L, const std::string& id) {
    for (const Split& s : L.splits)
        if (s.id == id) return &s;
    return nullptr;
}

bool inside(const Rect& r, int x, int y) {
    return x >= r.x && y >= r.y && x < r.x + r.w && y < r.y + r.h;
}

void opPush(Run& out, const std::string& op) {
    if (out.ops.size() < 256) out.ops.push_back(op);
}

std::string itos(int v) { return std::to_string(v); }

}  // namespace

int permille(const std::string& src) {
    std::string s = trim(src);
    bool neg = false;
    size_t i = 0;
    if (i < s.size() && s[i] == '-') { neg = true; i++; }
    long ip = 0;
    while (i < s.size() && s[i] >= '0' && s[i] <= '9') ip = ip * 10 + (s[i++] - '0');
    long fp = 0;
    if (i < s.size() && s[i] == '.') {
        i++;
        char buf[4];
        for (int k = 0; k < 3; k++) buf[k] = (i < s.size()) ? s[i++] : '0';
        buf[3] = 0;
        for (int k = 0; k < 3; k++) {
            if (buf[k] < '0' || buf[k] > '9') break;
            fp = fp * 10 + (buf[k] - '0');
        }
    }
    long v = ip * 1000 + fp;
    return static_cast<int>(neg ? -v : v);
}

Scene parseScene(const std::string& text) {
    Scene sc;
    std::vector<int> stack;
    for (const std::string& raw : splitLines(text)) {
        const std::string line = trim(raw);
        if (line.empty() || line[0] == '#') continue;
        const std::vector<std::string> t = tokenize(line);
        if (t.empty()) continue;
        const std::string& k = t[0];
        auto at = [&t](size_t i) -> std::string { return i < t.size() ? t[i] : std::string(); };
        if (k == "scene") {
            sc.id = at(1);
            sc.w = std::atoi(at(2).c_str());
            sc.h = std::atoi(at(3).c_str());
            sc.dpi = at(4);
            sc.state = at(5);
            sc.active = std::atoi(at(6).c_str());
            sc.title = at(7).empty() ? "BWRE" : at(7);
        } else if (k == "theme") {
            for (size_t i = 1; i < t.size(); i++) {
                const size_t eq = t[i].find('=');
                if (eq == std::string::npos || eq == 0) continue;
                const std::string key = t[i].substr(0, eq);
                const std::string val = t[i].substr(eq + 1);
                const int iv = std::atoi(val.c_str());
                if (key == "bg") sc.bg = val;
                else if (key == "chrome") sc.chrome = val;
                else if (key == "border") sc.border = val;
                else if (key == "text") sc.text = val;
                else if (key == "accent") sc.accent = val;
                else if (key == "panel") sc.panel = val;
                else if (key == "panelHeader") sc.panelHeader = val;
                else if (key == "tabActive") sc.tabActive = val;
                else if (key == "tabIdle") sc.tabIdle = val;
                else if (key == "btnHover") sc.btnHover = val;
                else if (key == "radius") sc.radius = iv;
                else if (key == "titleH") sc.titleH = iv;
                else if (key == "tabH") sc.tabH = iv;
                else if (key == "panelH") sc.panelH = iv;
                else if (key == "statusH") sc.statusH = iv;
                else if (key == "splitW") sc.splitW = iv;
                else if (key == "btnW") sc.btnW = iv;
                // unknown keys are ignored
            }
        } else if (k == "dock") {
            const int depth = std::atoi(at(1).c_str());
            Node nd;
            if (at(2) == "panel") {
                nd.kind = 0;
                nd.name = at(3);
            } else {
                nd.kind = 1;
                nd.axis = at(2).empty() ? 'h' : at(2)[0];
                nd.ratio = permille(at(3));
            }
            sc.nodes.push_back(nd);
            const int idx = static_cast<int>(sc.nodes.size()) - 1;
            while (static_cast<int>(stack.size()) > depth) stack.pop_back();
            if (depth == 0) {
                sc.root = idx;
            } else {
                if (static_cast<int>(stack.size()) < depth) return sc;  // malformed tree
                const int par = stack[static_cast<size_t>(depth - 1)];
                if (sc.nodes[static_cast<size_t>(par)].kind != 1 ||
                    sc.nodes[static_cast<size_t>(par)].nchild >= 2)
                    return sc;
                Node& p = sc.nodes[static_cast<size_t>(par)];
                p.child[p.nchild++] = idx;
            }
            stack.resize(static_cast<size_t>(depth) + 1);
            stack[static_cast<size_t>(depth)] = idx;
        } else if (k == "tabs") {
            sc.tabs.clear();
            for (size_t i = 2; i < t.size(); i++) sc.tabs.push_back(t[i]);
        } else if (k == "active") {
            sc.activeTab = std::atoi(at(1).c_str());
        } else if (k == "menu") {
            sc.menuOpen = std::atoi(at(1).c_str());
            sc.menuItems.clear();
            for (size_t i = 3; i < t.size(); i++) sc.menuItems.push_back(t[i]);
        } else if (k == "hits") {
            sc.hits.clear();
        } else if (k == "hit") {
            sc.hits.emplace_back(std::atoi(at(1).c_str()), std::atoi(at(2).c_str()));
        }
    }
    return sc;
}

std::vector<Event> parseEvents(const std::string& text) {
    std::vector<Event> out;
    for (const std::string& raw : splitLines(text)) {
        const std::string line = trim(raw);
        if (line.empty() || line[0] == '#') continue;
        const std::vector<std::string> t = tokenize(line);
        if (t.empty()) continue;
        Event e;
        e.type = t[0];
        if (t.size() > 1) e.a = t[1];
        if (t.size() > 2) e.b = t[2];
        if (t.size() > 3) e.c = t[3];
        out.push_back(e);
    }
    return out;
}

Layout layout(const Scene& sc, const std::vector<int>& ratios) {
    Layout L;
    const int W = sc.w, H = sc.h, bw = sc.btnW;
    push(L, "frame", "frame", 0, 0, W, H);
    push(L, "titlebar", "titlebar", 0, 0, W, sc.titleH);
    push(L, "button.min", "button", W - 3 * bw, 0, bw, sc.titleH);
    push(L, "button.max", "button", W - 2 * bw, 0, bw, sc.titleH);
    push(L, "button.close", "button", W - bw, 0, bw, sc.titleH);
    push(L, "tabstrip", "tabstrip", 0, sc.titleH, W, sc.tabH);

    int tx = 8;
    for (size_t i = 0; i < sc.tabs.size(); i++) {
        int tw = clamp(60 + 7 * utf16Len(sc.tabs[i]), 120, 220);
        if (tx + tw > W - 8) tw = std::max(0, W - 8 - tx);
        push(L, "tab." + itos(static_cast<int>(i)), "tab", tx, sc.titleH, tw, sc.tabH);
        push(L, "tabclose." + itos(static_cast<int>(i)), "tabclose",
             tx + tw - 24, sc.titleH + fdiv(sc.tabH - 16, 2), 16, 16);
        tx += tw + 2;
    }

    push(L, "statusbar", "statusbar", 0, H - sc.statusH, W, sc.statusH);
    const int dy = sc.titleH + sc.tabH;
    const int dh = H - dy - sc.statusH;
    push(L, "docarea", "docarea", 0, dy, W, dh);

    if (sc.root >= 0) {
        Rect doc{"", "", 0, dy, W, dh};
        walk(L, sc, sc.root, doc, ratios);
    }
    if (sc.menuOpen) {
        push(L, "menu", "menu", 8, sc.titleH, 200, 32 * static_cast<int>(sc.menuItems.size()));
        for (size_t i = 0; i < sc.menuItems.size(); i++)
            push(L, "menu." + itos(static_cast<int>(i)), "menuitem", 8,
                 sc.titleH + static_cast<int>(i) * 32, 200, 32);
    }
    return L;
}

std::string hitTest(const Scene& sc, const Layout& L, int x, int y,
                    const std::string& state, int menuOpen) {
    // 1. the menu overlay wins while it is open
    if (menuOpen) {
        const Rect* menu = findRect(L, "menu");
        if (menu && inside(*menu, x, y)) {
            for (size_t i = 0; i < sc.menuItems.size(); i++) {
                const std::string id = "menu." + itos(static_cast<int>(i));
                const Rect* it = findRect(L, id);
                if (it && inside(*it, x, y)) return id;
            }
            return "menu";
        }
    }
    // 2. resize border, only while normal; corners first
    if (state == "normal" && x >= 0 && x < sc.w && y >= 0 && y < sc.h) {
        const int e = kResize;
        const bool l = x < e, r = x >= sc.w - e, t = y < e, b = y >= sc.h - e;
        if (t && l) return "resize.nw";
        if (t && r) return "resize.ne";
        if (b && l) return "resize.sw";
        if (b && r) return "resize.se";
        if (t) return "resize.n";
        if (b) return "resize.s";
        if (l) return "resize.w";
        if (r) return "resize.e";
    }
    // 3. window buttons: close, max, min
    for (const char* id : {"button.close", "button.max", "button.min"}) {
        const Rect* r = findRect(L, id);
        if (r && inside(*r, x, y)) return id;
    }
    // 4. tabs: the close box wins over the tab body
    for (size_t i = 0; i < sc.tabs.size(); i++) {
        const std::string n = itos(static_cast<int>(i));
        const Rect* c = findRect(L, "tabclose." + n);
        if (c && inside(*c, x, y)) return "tabclose." + n;
        const Rect* t = findRect(L, "tab." + n);
        if (t && inside(*t, x, y)) return "tab." + n;
    }
    // 5. splitters
    for (const Split& s : L.splits)
        if (inside(s.sRect, x, y)) return "splitter." + s.id;
    // 6. panel headers
    for (const Rect& r : L.rects)
        if (r.role == "panelheader" && inside(r, x, y)) return r.id;
    // 7..10 chrome, then frame
    if (const Rect* r = findRect(L, "tabstrip"); r && inside(*r, x, y)) return "tabstrip";
    if (const Rect* r = findRect(L, "titlebar"); r && inside(*r, x, y)) return "caption";
    if (const Rect* r = findRect(L, "statusbar"); r && inside(*r, x, y)) return "statusbar";
    if (x >= 0 && y >= 0 && x < sc.w && y < sc.h) return "client";
    return "outside";
}

namespace {

enum DragMode { kNone = 0, kMove = 1, kResizeDrag = 2, kSplitter = 3 };

struct Drag {
    int mode = kNone;
    std::string edge;
    std::string sid;
    int lastX = 0, lastY = 0;
    bool snapped = false;  // one snap op per move drag
};

}  // namespace

Run run(const Scene& sc0, const std::vector<Event>& events) {
    Scene sc = sc0;  // tab close mutates the scene, like the reference
    Run out;
    Drag drag;
    std::string hover;
    bool haveHover = false;

    out.ratios.assign(64, -1);
    out.active = sc.active;
    out.state = sc.state;
    out.activeTab = sc.activeTab;
    out.menu = sc.menuOpen;

    // H lines are computed against the initial layout
    const Layout L0 = layout(sc);
    for (const auto& h : sc.hits)
        out.hits.push_back(hitTest(sc, L0, h.first, h.second, sc.state, sc.menuOpen));
    for (const Split& s : L0.splits) {
        const int id = std::atoi(s.id.c_str());
        if (id >= 0 && id < 64) out.ratios[static_cast<size_t>(id)] = s.ratio;
    }

    for (const Event& e : events) {
        const int px = std::atoi(e.a.c_str());
        const int py = std::atoi(e.b.c_str());
        if (e.type == "down") {
            Layout Lc = layout(sc, out.ratios);
            std::string tok = hitTest(sc, Lc, px, py, out.state, out.menu);
            if (!out.active) {
                out.active = 1;
                opPush(out, "activate");
            }
            // a click outside the open menu closes it first
            if (out.menu && !startsWith(tok, "menu")) {
                out.menu = 0;
                opPush(out, "menu.close");
                Lc = layout(sc, out.ratios);
                tok = hitTest(sc, Lc, px, py, out.state, out.menu);
            }
            if (tok == "caption" || tok == "tabstrip") {
                drag.mode = kMove;
                drag.lastX = px;
                drag.lastY = py;
                drag.snapped = false;
                opPush(out, "drag.start move");
            } else if (startsWith(tok, "resize.")) {
                drag.mode = kResizeDrag;
                drag.edge = tok.substr(7);
                drag.lastX = px;
                drag.lastY = py;
                opPush(out, "resize.start " + drag.edge);
            } else if (tok == "button.min") {
                out.state = "minimized";
                opPush(out, "minimize");
            } else if (tok == "button.max") {
                if (out.state == "maximized") { out.state = "normal"; opPush(out, "restore"); }
                else { out.state = "maximized"; opPush(out, "maximize"); }
            } else if (tok == "button.close") {
                opPush(out, "close");
            } else if (startsWith(tok, "tabclose.")) {
                const int i = std::atoi(tok.c_str() + 9);
                opPush(out, "close-tab " + itos(i));
                if (i >= 0 && i < static_cast<int>(sc.tabs.size()))
                    sc.tabs.erase(sc.tabs.begin() + i);
                out.activeTab = clamp(out.activeTab, 0, std::max(0, static_cast<int>(sc.tabs.size()) - 1));
                if (sc.tabs.empty()) opPush(out, "close");
            } else if (startsWith(tok, "tab.")) {
                out.activeTab = std::atoi(tok.c_str() + 4);
                opPush(out, "activate-tab " + itos(out.activeTab));
            } else if (startsWith(tok, "splitter.")) {
                drag.mode = kSplitter;
                drag.sid = tok.substr(9);
                drag.lastX = px;
                drag.lastY = py;
                opPush(out, "splitter.start " + drag.sid);
            } else if (startsWith(tok, "panelheader.")) {
                opPush(out, "panel.drag " + tok.substr(12));
            } else if (startsWith(tok, "menu.")) {
                opPush(out, "menu.command " + tok.substr(5));
                out.menu = 0;
            }
        } else if (e.type == "move") {
            if (drag.mode == kMove) {
                const int dx = px - drag.lastX, dy = py - drag.lastY;
                drag.lastX = px;
                drag.lastY = py;
                opPush(out, "window.move " + itos(dx) + " " + itos(dy));
                if (!drag.snapped) {
                    if (py <= 6) { opPush(out, "snap.top"); drag.snapped = true; }
                    else if (px <= 6) { opPush(out, "snap.left"); drag.snapped = true; }
                    else if (px >= sc.w - 6) { opPush(out, "snap.right"); drag.snapped = true; }
                }
            } else if (drag.mode == kResizeDrag) {
                const int dx = px - drag.lastX, dy = py - drag.lastY;
                drag.lastX = px;
                drag.lastY = py;
                opPush(out, "resize " + drag.edge + " " + itos(dx) + " " + itos(dy));
            } else if (drag.mode == kSplitter) {
                const Layout Lc = layout(sc, out.ratios);
                const Split* sp = findSplit(Lc, drag.sid);
                if (sp) {
                    const int pos = sp->axis == 'h' ? px - sp->rect.x : py - sp->rect.y;
                    const int ratio = clamp(fdiv(1000 * pos + fdiv(sp->avail, 2), sp->avail), 200, 800);
                    const int sid = std::atoi(drag.sid.c_str());
                    if (sid >= 0 && sid < 64) out.ratios[static_cast<size_t>(sid)] = ratio;
                    opPush(out, "splitter " + drag.sid + " " + itos(ratio));
                }
            } else {
                const Layout Lc = layout(sc, out.ratios);
                const std::string tok = hitTest(sc, Lc, px, py, out.state, out.menu);
                if (!haveHover || tok != hover) {
                    haveHover = true;
                    hover = tok;
                    opPush(out, "hover " + tok);
                }
            }
        } else if (e.type == "up") {
            if (drag.mode != kNone) {
                opPush(out, std::string(drag.mode == kMove ? "drag"
                                     : drag.mode == kResizeDrag ? "resize" : "splitter") + ".end");
                drag.mode = kNone;
            }
        } else if (e.type == "dbl") {
            const Layout Lc = layout(sc, out.ratios);
            const std::string tok = hitTest(sc, Lc, px, py, out.state, out.menu);
            if (tok == "caption" || tok == "tabstrip") {
                if (out.state == "maximized") { out.state = "normal"; opPush(out, "restore"); }
                else { out.state = "maximized"; opPush(out, "maximize"); }
            }
        } else if (e.type == "key") {
            if (e.a == "Escape" && out.menu) {
                out.menu = 0;
                opPush(out, "menu.close");
            } else if (e.a == "F11") {
                if (out.state == "maximized") { out.state = "normal"; opPush(out, "restore"); }
                else { out.state = "maximized"; opPush(out, "maximize"); }
            }
        }
    }
    out.layout = layout(sc, out.ratios);
    return out;
}

void emit(const Scene& sc, const std::vector<Event>& events, const std::string& lang, FILE* out) {
    const Run r = run(sc, events);
    std::fprintf(out, "%s %s\n", kSpec, lang.c_str());
    for (const Rect& rc : r.layout.rects)
        std::fprintf(out, "L %s %s %d %d %d %d\n", rc.id.c_str(), rc.role.c_str(), rc.x, rc.y, rc.w, rc.h);
    for (size_t i = 0; i < r.hits.size(); i++)
        std::fprintf(out, "H %d %d %s\n", sc.hits[i].first, sc.hits[i].second, r.hits[i].c_str());
    for (const std::string& op : r.ops) std::fprintf(out, "O %s\n", op.c_str());
    std::fprintf(out, "S active=%d state=%s tab=%d menu=%d ratios=",
                 r.active ? 1 : 0, r.state.c_str(), r.activeTab, r.menu ? 1 : 0);
    if (r.layout.splits.empty()) {
        std::fputs("-", out);
    } else {
        for (size_t i = 0; i < r.layout.splits.size(); i++) {
            const Split& s = r.layout.splits[i];
            const int sid = std::atoi(s.id.c_str());
            const int ratio = (sid >= 0 && sid < 64 && r.ratios[static_cast<size_t>(sid)] >= 0)
                                  ? r.ratios[static_cast<size_t>(sid)] : s.ratio;
            std::fprintf(out, "%s%s:%d", i ? ";" : "", s.id.c_str(), ratio);
        }
    }
    std::fputs("\nEND\n", out);
}

namespace {

void svgEsc(FILE* out, const std::string& s) {
    for (char c : s) {
        if (c == '&') std::fputs("&amp;", out);
        else if (c == '<') std::fputs("&lt;", out);
        else if (c == '>') std::fputs("&gt;", out);
        else std::fputc(c, out);
    }
}

const char* roleFill(const Scene& sc, const Rect& r) {
    if (r.role == "titlebar" || r.role == "tabstrip" || r.role == "statusbar" || r.role == "button")
        return sc.chrome.c_str();
    if (r.role == "panel") return sc.panel.c_str();
    if (r.role == "panelheader") return sc.panelHeader.c_str();
    if (r.role == "splitter") return sc.border.c_str();
    if (r.role == "tab" || r.role == "tabclose") return sc.tabActive.c_str();
    if (r.role == "menu" || r.role == "menuitem") return sc.panel.c_str();
    return sc.bg.c_str();
}

}  // namespace

void svg(const Scene& sc, const Run& r, FILE* out) {
    std::fprintf(out,
                 "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" "
                 "font-family=\"Segoe UI, sans-serif\">\n", sc.w, sc.h);
    for (const Rect& rc : r.layout.rects) {
        if (rc.w <= 0 || rc.h <= 0) continue;
        std::fprintf(out, "<rect x=\"%d\" y=\"%d\" width=\"%d\" height=\"%d\" fill=\"%s\"",
                     rc.x, rc.y, rc.w, rc.h, roleFill(sc, rc));
        if (rc.role == "frame")
            std::fprintf(out, " stroke=\"%s\" stroke-width=\"1\"", sc.border.c_str());
        std::fputs("/>\n", out);
    }
    std::fprintf(out, "<text x=\"12\" y=\"%d\" fill=\"%s\" font-size=\"13\">",
                 sc.titleH / 2 + 5, sc.text.c_str());
    svgEsc(out, sc.title);
    std::fputs("</text>\n", out);
    for (const Rect& rc : r.layout.rects) {
        if (rc.role != "tab" && rc.role != "menuitem") continue;
        std::fprintf(out, "<text x=\"%d\" y=\"%d\" fill=\"%s\" font-size=\"12\">",
                     rc.x + 10, rc.y + rc.h / 2 + 4, sc.text.c_str());
        const int idx = std::atoi(rc.id.c_str() + (rc.role == "tab" ? 4 : 5));
        if (rc.role == "tab") {
            if (idx >= 0 && idx < static_cast<int>(sc.tabs.size())) svgEsc(out, sc.tabs[static_cast<size_t>(idx)]);
        } else {
            if (idx >= 0 && idx < static_cast<int>(sc.menuItems.size()))
                svgEsc(out, sc.menuItems[static_cast<size_t>(idx)]);
        }
        std::fputs("</text>\n", out);
    }
    std::fputs("</svg>\n", out);
}

std::string readFile(const std::string& path) {
    std::ifstream in(path.c_str(), std::ios::binary);
    if (!in) return std::string();
    std::ostringstream ss;
    ss << in.rdbuf();
    return ss.str();
}

}  // namespace bwre
