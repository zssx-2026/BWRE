/* bwre.c — BWRE/1 engine: parse, layout, hit-test, interaction, canonical output. */
#include "bwre.h"

#include <ctype.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

/* ---------- integer helpers ---------- */

/* floor(a/b) for b > 0 — C truncates toward zero, the spec floors. */
static int fdiv(int a, int b) {
    int q = a / b;
    if ((a % b) != 0 && ((a < 0) != (b < 0))) q--;
    return q;
}

static int clamp(int v, int lo, int hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static void trim(char* s) {
    size_t n = strlen(s);
    while (n && (unsigned char)s[n - 1] <= ' ') s[--n] = 0;
    size_t i = 0;
    while (s[i] && (unsigned char)s[i] <= ' ') i++;
    if (i) memmove(s, s + i, n - i + 1);
}

/* Whitespace separated tokens; "..." groups a token and \" is a literal quote. */
static int tokenize(const char* line, char toks[][BWRE_LABELLEN], int max) {
    int n = 0;
    const char* p = line;
    while (*p) {
        while (*p && (unsigned char)*p <= ' ') p++;
        if (!*p) break;
        if (n >= max) break;
        char* o = toks[n];
        size_t oi = 0;
        if (*p == '"') {
            p++;
            while (*p && *p != '"') {
                if (*p == '\\' && p[1]) p++;
                if (oi + 1 < BWRE_LABELLEN) o[oi++] = *p;
                p++;
            }
            if (*p) p++;
        } else {
            while (*p && (unsigned char)*p > ' ') {
                if (oi + 1 < BWRE_LABELLEN) o[oi++] = *p;
                p++;
            }
        }
        o[oi] = 0;
        n++;
    }
    return n;
}

static const char* tk(char toks[][BWRE_LABELLEN], int nt, int i) {
    return (i >= 0 && i < nt) ? toks[i] : "";
}

/* Tab labels are measured the way the reference does: UTF-16 code units.
 * (The spec says code points; they agree for every BMP character.) */
static int utf16_len(const char* s) {
    int n = 0;
    const unsigned char* p = (const unsigned char*)s;
    while (*p) {
        unsigned cp;
        if (*p < 0x80) { cp = *p; p += 1; }
        else if ((*p & 0xE0) == 0xC0 && p[1]) { cp = ((unsigned)(p[0] & 0x1F) << 6) | (p[1] & 0x3F); p += 2; }
        else if ((*p & 0xF0) == 0xE0 && p[1] && p[2]) {
            cp = ((unsigned)(p[0] & 0x0F) << 12) | ((unsigned)(p[1] & 0x3F) << 6) | (p[2] & 0x3F);
            p += 3;
        } else if ((*p & 0xF8) == 0xF0 && p[1] && p[2] && p[3]) {
            cp = ((unsigned)(p[0] & 0x07) << 18) | ((unsigned)(p[1] & 0x3F) << 12) |
                 ((unsigned)(p[2] & 0x3F) << 6) | (p[3] & 0x3F);
            p += 4;
        } else { cp = *p; p += 1; }
        n += (cp > 0xFFFF) ? 2 : 1;
    }
    return n;
}

int bwre_permille(const char* s) {
    const char* p = s;
    while (*p && (unsigned char)*p <= ' ') p++;
    int neg = 0;
    if (*p == '-') { neg = 1; p++; }
    int ip = 0;
    while (*p >= '0' && *p <= '9') { ip = ip * 10 + (*p - '0'); p++; }
    int fp = 0;
    if (*p == '.') {
        char buf[4];
        int k;
        p++;
        for (k = 0; k < 3; k++) buf[k] = *p ? *p++ : '0';
        buf[3] = 0;
        const char* q = buf;
        while (*q >= '0' && *q <= '9') { fp = fp * 10 + (*q - '0'); q++; }
    }
    int v = ip * 1000 + fp;
    return neg ? -v : v;
}

/* ---------- scene ---------- */

void bwre_scene_init(BwreScene* sc) {
    memset(sc, 0, sizeof *sc);
    strcpy(sc->id, "scene");
    sc->w = 800;
    sc->h = 600;
    strcpy(sc->dpi, "1");
    strcpy(sc->state, "normal");
    sc->active = 1;
    strcpy(sc->title, "BWRE");
    sc->titleH = 40; sc->tabH = 32; sc->panelH = 28; sc->statusH = 24;
    sc->splitW = 6; sc->btnW = 46; sc->radius = 8;
    strcpy(sc->bg, "#1b1b1b"); strcpy(sc->chrome, "#2b2b2b"); strcpy(sc->border, "#0e0e0e");
    strcpy(sc->text, "#d6d6d6"); strcpy(sc->accent, "#2d7ff9"); strcpy(sc->panel, "#232323");
    strcpy(sc->panelHeader, "#2f2f2f"); strcpy(sc->tabActive, "#3a3a3a");
    strcpy(sc->tabIdle, "#262626"); strcpy(sc->btnHover, "#3f3f3f");
    sc->root = -1;
    sc->activeTab = 0;
    sc->menuOpen = 0;
    sc->ntabs = 0;
    sc->nmenu = 0;
    sc->nhits = 0;
    sc->nnodes = 0;
}

static void theme_set(BwreScene* sc, const char* key, const char* val) {
    if (!strcmp(key, "bg")) strcpy(sc->bg, val);
    else if (!strcmp(key, "chrome")) strcpy(sc->chrome, val);
    else if (!strcmp(key, "border")) strcpy(sc->border, val);
    else if (!strcmp(key, "text")) strcpy(sc->text, val);
    else if (!strcmp(key, "accent")) strcpy(sc->accent, val);
    else if (!strcmp(key, "panel")) strcpy(sc->panel, val);
    else if (!strcmp(key, "panelHeader")) strcpy(sc->panelHeader, val);
    else if (!strcmp(key, "tabActive")) strcpy(sc->tabActive, val);
    else if (!strcmp(key, "tabIdle")) strcpy(sc->tabIdle, val);
    else if (!strcmp(key, "btnHover")) strcpy(sc->btnHover, val);
    else if (!strcmp(key, "radius")) sc->radius = atoi(val);
    else if (!strcmp(key, "titleH")) sc->titleH = atoi(val);
    else if (!strcmp(key, "tabH")) sc->tabH = atoi(val);
    else if (!strcmp(key, "panelH")) sc->panelH = atoi(val);
    else if (!strcmp(key, "statusH")) sc->statusH = atoi(val);
    else if (!strcmp(key, "splitW")) sc->splitW = atoi(val);
    else if (!strcmp(key, "btnW")) sc->btnW = atoi(val);
    /* unknown keys are ignored, as the spec requires */
}

int bwre_parse_scene_text(BwreScene* sc, const char* text) {
    const char* p = text;
    char line[BWRE_LINE_MAX];
    char toks[64][BWRE_LABELLEN];
    int stack[BWRE_MAX_NODES];
    int sp = 0;

    bwre_scene_init(sc);
    while (*p) {
        const char* e = strchr(p, '\n');
        size_t len = e ? (size_t)(e - p) : strlen(p);
        if (len >= sizeof line) len = sizeof line - 1;
        memcpy(line, p, len);
        line[len] = 0;
        if (len && line[len - 1] == '\r') line[len - 1] = 0;
        trim(line);
        if (line[0] && line[0] != '#') {
            int nt = tokenize(line, toks, 64);
            if (nt > 0) {
                const char* k = toks[0];
                if (!strcmp(k, "scene")) {
                    snprintf(sc->id, sizeof sc->id, "%s", tk(toks, nt, 1));
                    sc->w = atoi(tk(toks, nt, 2));
                    sc->h = atoi(tk(toks, nt, 3));
                    snprintf(sc->dpi, sizeof sc->dpi, "%s", tk(toks, nt, 4));
                    snprintf(sc->state, sizeof sc->state, "%s", tk(toks, nt, 5));
                    sc->active = atoi(tk(toks, nt, 6));
                    snprintf(sc->title, sizeof sc->title, "%s", tk(toks, nt, 7)[0] ? tk(toks, nt, 7) : "BWRE");
                } else if (!strcmp(k, "theme")) {
                    for (int i = 1; i < nt; i++) {
                        char* eq = strchr(toks[i], '=');
                        if (eq && eq != toks[i]) {
                            *eq = 0;
                            theme_set(sc, toks[i], eq + 1);
                        }
                    }
                } else if (!strcmp(k, "dock")) {
                    int depth = atoi(tk(toks, nt, 1));
                    if (depth < 0 || depth >= BWRE_MAX_NODES || sc->nnodes >= BWRE_MAX_NODES) return -1;
                    int idx = sc->nnodes++;
                    BwreNode* nd = &sc->nodes[idx];
                    memset(nd, 0, sizeof *nd);
                    if (!strcmp(tk(toks, nt, 2), "panel")) {
                        nd->kind = 0;
                        snprintf(nd->name, sizeof nd->name, "%s", tk(toks, nt, 3));
                    } else {
                        nd->kind = 1;
                        nd->axis = tk(toks, nt, 2)[0];
                        nd->ratio = bwre_permille(tk(toks, nt, 3));
                    }
                    while (sp > depth) sp--;
                    if (depth == 0) {
                        sc->root = idx;
                    } else {
                        int par = (depth - 1 < sp) ? stack[depth - 1] : -1;
                        if (par < 0 || sc->nodes[par].kind != 1 || sc->nodes[par].nchild >= 2) return -1;
                        sc->nodes[par].child[sc->nodes[par].nchild++] = idx;
                    }
                    stack[depth] = idx;
                    sp = depth + 1;
                } else if (!strcmp(k, "tabs")) {
                    sc->ntabs = 0;
                    for (int i = 2; i < nt && sc->ntabs < BWRE_MAX_TABS; i++)
                        snprintf(sc->tabs[sc->ntabs++], BWRE_LABELLEN, "%s", toks[i]);
                } else if (!strcmp(k, "active")) {
                    sc->activeTab = atoi(tk(toks, nt, 1));
                } else if (!strcmp(k, "menu")) {
                    sc->menuOpen = atoi(tk(toks, nt, 1));
                    sc->nmenu = 0;
                    for (int i = 3; i < nt && sc->nmenu < BWRE_MAX_MENU; i++)
                        snprintf(sc->menuItems[sc->nmenu++], BWRE_LABELLEN, "%s", toks[i]);
                } else if (!strcmp(k, "hits")) {
                    sc->nhits = 0;
                } else if (!strcmp(k, "hit")) {
                    if (sc->nhits < BWRE_MAX_HITS) {
                        sc->hits[sc->nhits][0] = atoi(tk(toks, nt, 1));
                        sc->hits[sc->nhits][1] = atoi(tk(toks, nt, 2));
                        sc->nhits++;
                    }
                }
            }
        }
        if (!e) break;
        p = e + 1;
    }
    return 0;
}

int bwre_parse_events_text(BwreEvent* ev, int max, const char* text) {
    const char* p = text;
    char line[BWRE_LINE_MAX];
    char toks[8][BWRE_LABELLEN];
    int n = 0;

    while (*p) {
        const char* e = strchr(p, '\n');
        size_t len = e ? (size_t)(e - p) : strlen(p);
        if (len >= sizeof line) len = sizeof line - 1;
        memcpy(line, p, len);
        line[len] = 0;
        if (len && line[len - 1] == '\r') line[len - 1] = 0;
        trim(line);
        if (line[0] && line[0] != '#') {
            int nt = tokenize(line, toks, 8);
            if (nt > 0 && n < max) {
                BwreEvent* x = &ev[n++];
                memset(x, 0, sizeof *x);
                snprintf(x->type, sizeof x->type, "%.7s", toks[0]);
                snprintf(x->a, BWRE_LABELLEN, "%s", tk(toks, nt, 1));
                snprintf(x->b, BWRE_LABELLEN, "%s", tk(toks, nt, 2));
                snprintf(x->c, BWRE_LABELLEN, "%s", tk(toks, nt, 3));
            }
        }
        if (!e) break;
        p = e + 1;
    }
    return n;
}

/* ---------- layout ---------- */

static void push(BwreLayout* L, const char* id, const char* role, int x, int y, int w, int h) {
    if (L->nrects >= BWRE_MAX_RECTS) return;
    BwreRect* r = &L->rects[L->nrects++];
    snprintf(r->id, sizeof r->id, "%s", id);
    snprintf(r->role, sizeof r->role, "%s", role);
    r->x = x; r->y = y; r->w = w; r->h = h;
}

static void walk(BwreLayout* L, const BwreScene* sc, int idx, BwreRect rect, const int* ratios) {
    const BwreNode* nd = &sc->nodes[idx];
    char id[BWRE_IDLEN];
    if (nd->kind == 0) {
        snprintf(id, sizeof id, "panel.%s", nd->name);
        push(L, id, "panel", rect.x, rect.y, rect.w, rect.h);
        snprintf(id, sizeof id, "panelheader.%s", nd->name);
        push(L, id, "panelheader", rect.x, rect.y, rect.w, sc->panelH);
        return;
    }
    {
        int horiz = nd->axis == 'h';
        int avail = (horiz ? rect.w : rect.h) - sc->splitW;
        int sid = L->nsplits + 1;
        int ratio = (ratios && ratios[sid] >= 0) ? ratios[sid] : nd->ratio;
        int a = fdiv(avail * ratio + 500, 1000);
        int minc = BWRE_MIN_CHILD < avail ? BWRE_MIN_CHILD : avail;
        BwreRect aRect, sRect, bRect;
        BwreSplit* sp;

        a = clamp(a, minc, avail - minc);
        memset(&aRect, 0, sizeof aRect);
        memset(&sRect, 0, sizeof sRect);
        memset(&bRect, 0, sizeof bRect);
        if (horiz) {
            aRect.x = rect.x; aRect.y = rect.y; aRect.w = a; aRect.h = rect.h;
            sRect.x = rect.x + a; sRect.y = rect.y; sRect.w = sc->splitW; sRect.h = rect.h;
            bRect.x = rect.x + a + sc->splitW; bRect.y = rect.y; bRect.w = avail - a; bRect.h = rect.h;
        } else {
            aRect.x = rect.x; aRect.y = rect.y; aRect.w = rect.w; aRect.h = a;
            sRect.x = rect.x; sRect.y = rect.y + a; sRect.w = rect.w; sRect.h = sc->splitW;
            bRect.x = rect.x; bRect.y = rect.y + a + sc->splitW; bRect.w = rect.w; bRect.h = avail - a;
        }
        if (L->nsplits >= BWRE_MAX_SPLITS) return;
        sp = &L->splits[L->nsplits++];
        snprintf(sp->id, sizeof sp->id, "%d", sid);
        sp->axis = nd->axis;
        sp->ratio = ratio;
        sp->rect = rect;
        sp->sRect = sRect;
        sp->avail = avail;

        walk(L, sc, nd->child[0], aRect, ratios);
        snprintf(id, sizeof id, "splitter.%d", sid);
        push(L, id, "splitter", sRect.x, sRect.y, sRect.w, sRect.h);
        walk(L, sc, nd->child[1], bRect, ratios);
    }
}

void bwre_layout(const BwreScene* sc, const int* ratios, BwreLayout* L) {
    int W = sc->w, H = sc->h;
    int bw = sc->btnW;
    int tx, dy, dh;
    char id[BWRE_IDLEN];

    L->nrects = 0;
    L->nsplits = 0;

    push(L, "frame", "frame", 0, 0, W, H);
    push(L, "titlebar", "titlebar", 0, 0, W, sc->titleH);
    push(L, "button.min", "button", W - 3 * bw, 0, bw, sc->titleH);
    push(L, "button.max", "button", W - 2 * bw, 0, bw, sc->titleH);
    push(L, "button.close", "button", W - bw, 0, bw, sc->titleH);
    push(L, "tabstrip", "tabstrip", 0, sc->titleH, W, sc->tabH);

    tx = 8;
    for (int i = 0; i < sc->ntabs; i++) {
        int tw = clamp(60 + 7 * utf16_len(sc->tabs[i]), 120, 220);
        if (tx + tw > W - 8) tw = (W - 8 - tx) > 0 ? (W - 8 - tx) : 0;
        snprintf(id, sizeof id, "tab.%d", i);
        push(L, id, "tab", tx, sc->titleH, tw, sc->tabH);
        snprintf(id, sizeof id, "tabclose.%d", i);
        push(L, id, "tabclose", tx + tw - 24, sc->titleH + fdiv(sc->tabH - 16, 2), 16, 16);
        tx += tw + 2;
    }

    push(L, "statusbar", "statusbar", 0, H - sc->statusH, W, sc->statusH);
    dy = sc->titleH + sc->tabH;
    dh = H - dy - sc->statusH;
    push(L, "docarea", "docarea", 0, dy, W, dh);

    if (sc->root >= 0) {
        BwreRect doc;
        memset(&doc, 0, sizeof doc);
        doc.x = 0; doc.y = dy; doc.w = W; doc.h = dh;
        walk(L, sc, sc->root, doc, ratios);
    }

    if (sc->menuOpen) {
        push(L, "menu", "menu", 8, sc->titleH, 200, 32 * sc->nmenu);
        for (int i = 0; i < sc->nmenu; i++) {
            snprintf(id, sizeof id, "menu.%d", i);
            push(L, id, "menuitem", 8, sc->titleH + i * 32, 200, 32);
        }
    }
}

/* ---------- hit test ---------- */

static const BwreRect* find_rect(const BwreLayout* L, const char* id) {
    for (int i = 0; i < L->nrects; i++)
        if (!strcmp(L->rects[i].id, id)) return &L->rects[i];
    return NULL;
}

static const BwreSplit* find_split(const BwreLayout* L, const char* id) {
    for (int i = 0; i < L->nsplits; i++)
        if (!strcmp(L->splits[i].id, id)) return &L->splits[i];
    return NULL;
}

static int inside(const BwreRect* r, int x, int y) {
    return x >= r->x && y >= r->y && x < r->x + r->w && y < r->y + r->h;
}

const char* bwre_hit_test(const BwreScene* sc, const BwreLayout* L, int x, int y,
                          const char* state, int menuOpen, char* out, size_t cap) {
    snprintf(out, cap, "outside");

    /* 1. menu overlay wins over everything while it is open */
    if (menuOpen) {
        const BwreRect* menu = find_rect(L, "menu");
        if (menu && inside(menu, x, y)) {
            for (int i = 0; i < sc->nmenu; i++) {
                char id[BWRE_IDLEN];
                snprintf(id, sizeof id, "menu.%d", i);
                const BwreRect* it = find_rect(L, id);
                if (it && inside(it, x, y)) {
                    snprintf(out, cap, "%s", id);
                    return out;
                }
            }
            snprintf(out, cap, "menu");
            return out;
        }
    }
    /* 2. resize border, only while the window is normal; corners first */
    if (!strcmp(state, "normal") && x >= 0 && x < sc->w && y >= 0 && y < sc->h) {
        const int e = BWRE_RESIZE;
        int l = x < e, r = x >= sc->w - e, t = y < e, b = y >= sc->h - e;
        if (t && l) { snprintf(out, cap, "resize.nw"); return out; }
        if (t && r) { snprintf(out, cap, "resize.ne"); return out; }
        if (b && l) { snprintf(out, cap, "resize.sw"); return out; }
        if (b && r) { snprintf(out, cap, "resize.se"); return out; }
        if (t) { snprintf(out, cap, "resize.n"); return out; }
        if (b) { snprintf(out, cap, "resize.s"); return out; }
        if (l) { snprintf(out, cap, "resize.w"); return out; }
        if (r) { snprintf(out, cap, "resize.e"); return out; }
    }
    /* 3. window buttons: close, max, min */
    {
        static const char* ids[3] = {"button.close", "button.max", "button.min"};
        for (int i = 0; i < 3; i++) {
            const BwreRect* r = find_rect(L, ids[i]);
            if (r && inside(r, x, y)) { snprintf(out, cap, "%s", ids[i]); return out; }
        }
    }
    /* 4. tabs: the close box wins over the tab body */
    for (int i = 0; i < sc->ntabs; i++) {
        char id[BWRE_IDLEN];
        snprintf(id, sizeof id, "tabclose.%d", i);
        const BwreRect* c = find_rect(L, id);
        if (c && inside(c, x, y)) { snprintf(out, cap, "%s", id); return out; }
        snprintf(id, sizeof id, "tab.%d", i);
        const BwreRect* t = find_rect(L, id);
        if (t && inside(t, x, y)) { snprintf(out, cap, "%s", id); return out; }
    }
    /* 5. splitters */
    for (int i = 0; i < L->nsplits; i++) {
        if (inside(&L->splits[i].sRect, x, y)) {
            snprintf(out, cap, "splitter.%s", L->splits[i].id);
            return out;
        }
    }
    /* 6. panel headers */
    for (int i = 0; i < L->nrects; i++) {
        if (!strcmp(L->rects[i].role, "panelheader") && inside(&L->rects[i], x, y)) {
            snprintf(out, cap, "%s", L->rects[i].id);
            return out;
        }
    }
    /* 7..10 fall through chrome, then frame */
    {
        const BwreRect* r;
        if ((r = find_rect(L, "tabstrip")) && inside(r, x, y)) { snprintf(out, cap, "tabstrip"); return out; }
        if ((r = find_rect(L, "titlebar")) && inside(r, x, y)) { snprintf(out, cap, "caption"); return out; }
        if ((r = find_rect(L, "statusbar")) && inside(r, x, y)) { snprintf(out, cap, "statusbar"); return out; }
    }
    if (x >= 0 && y >= 0 && x < sc->w && y < sc->h) { snprintf(out, cap, "client"); return out; }
    snprintf(out, cap, "outside");
    return out;
}

/* ---------- interaction state machine ---------- */

static void op_push(BwreRun* out, const char* fmt, ...) {
    va_list ap;
    if (out->nops >= BWRE_MAX_OPS) return;
    va_start(ap, fmt);
    vsnprintf(out->ops[out->nops], BWRE_OPLEN, fmt, ap);
    va_end(ap);
    out->nops++;
}

/* drag modes */
enum { DRAG_NONE = 0, DRAG_MOVE = 1, DRAG_RESIZE = 2, DRAG_SPLITTER = 3 };

typedef struct {
    int mode;
    char edge[8];
    char sid[16];
    int lastX, lastY;
    int snapped;    /* snap latch: one snap op per move drag */
} BwreDrag;

void bwre_run(const BwreScene* sc0, const BwreEvent* ev, int nev, BwreRun* out) {
    BwreScene sc = *sc0;   /* tab close mutates the scene, like the reference */
    BwreLayout L0;
    BwreLayout Lc;
    BwreDrag drag;
    char tok[BWRE_IDLEN];
    char prev[BWRE_IDLEN];
    int haveHover = 0;
    int k;

    memset(out, 0, sizeof *out);
    memset(&drag, 0, sizeof drag);
    out->nops = 0;
    out->nhits = 0;

    for (k = 0; k < BWRE_MAX_SPLITS + 2; k++) out->ratios[k] = -1;

    /* H lines are computed against the initial layout */
    bwre_layout(&sc, NULL, &L0);
    out->nhits = sc.nhits;
    for (k = 0; k < sc.nhits; k++) {
        bwre_hit_test(&sc, &L0, sc.hits[k][0], sc.hits[k][1], sc.state, sc.menuOpen,
                      out->hits[k], BWRE_IDLEN);
    }
    for (k = 0; k < L0.nsplits; k++) {
        int id = atoi(L0.splits[k].id);
        if (id >= 0 && id < BWRE_MAX_SPLITS + 2) out->ratios[id] = L0.splits[k].ratio;
    }

    out->active = sc.active;
    snprintf(out->state, sizeof out->state, "%s", sc.state);
    out->activeTab = sc.activeTab;
    out->menu = sc.menuOpen;

    for (int e = 0; e < nev; e++) {
        const BwreEvent* x = &ev[e];
        int px = atoi(x->a), py = atoi(x->b);

        if (!strcmp(x->type, "down")) {
            bwre_layout(&sc, out->ratios, &Lc);
            bwre_hit_test(&sc, &Lc, px, py, out->state, out->menu, tok, sizeof tok);
            if (!out->active) {
                out->active = 1;
                op_push(out, "activate");
            }
            /* a click outside the open menu closes it first */
            if (out->menu && strncmp(tok, "menu", 4) != 0) {
                out->menu = 0;
                op_push(out, "menu.close");
                bwre_layout(&sc, out->ratios, &Lc);
                bwre_hit_test(&sc, &Lc, px, py, out->state, out->menu, tok, sizeof tok);
            }
            if (!strcmp(tok, "caption") || !strcmp(tok, "tabstrip")) {
                drag.mode = DRAG_MOVE;
                drag.lastX = px;
                drag.lastY = py;
                drag.snapped = 0;
                op_push(out, "drag.start move");
            } else if (!strncmp(tok, "resize.", 7)) {
                drag.mode = DRAG_RESIZE;
                snprintf(drag.edge, sizeof drag.edge, "%.7s", tok + 7);
                drag.lastX = px;
                drag.lastY = py;
                op_push(out, "resize.start %s", drag.edge);
            } else if (!strcmp(tok, "button.min")) {
                snprintf(out->state, sizeof out->state, "minimized");
                op_push(out, "minimize");
            } else if (!strcmp(tok, "button.max")) {
                if (!strcmp(out->state, "maximized")) {
                    snprintf(out->state, sizeof out->state, "normal");
                    op_push(out, "restore");
                } else {
                    snprintf(out->state, sizeof out->state, "maximized");
                    op_push(out, "maximize");
                }
            } else if (!strcmp(tok, "button.close")) {
                op_push(out, "close");
            } else if (!strncmp(tok, "tabclose.", 9)) {
                int i = atoi(tok + 9);
                op_push(out, "close-tab %d", i);
                if (i >= 0 && i < sc.ntabs) {
                    for (k = i; k < sc.ntabs - 1; k++)
                        memcpy(sc.tabs[k], sc.tabs[k + 1], BWRE_LABELLEN);
                    sc.ntabs--;
                }
                out->activeTab = clamp(out->activeTab, 0, sc.ntabs - 1 > 0 ? sc.ntabs - 1 : 0);
                if (sc.ntabs == 0) op_push(out, "close");
            } else if (!strncmp(tok, "tab.", 4)) {
                out->activeTab = atoi(tok + 4);
                op_push(out, "activate-tab %d", out->activeTab);
            } else if (!strncmp(tok, "splitter.", 9)) {
                drag.mode = DRAG_SPLITTER;
                snprintf(drag.sid, sizeof drag.sid, "%.15s", tok + 9);
                drag.lastX = px;
                drag.lastY = py;
                op_push(out, "splitter.start %s", drag.sid);
            } else if (!strncmp(tok, "panelheader.", 12)) {
                op_push(out, "panel.drag %s", tok + 12);
            } else if (!strncmp(tok, "menu.", 5)) {
                op_push(out, "menu.command %s", tok + 5);
                out->menu = 0;
            }
        } else if (!strcmp(x->type, "move")) {
            if (drag.mode == DRAG_MOVE) {
                int dx = px - drag.lastX, dy = py - drag.lastY;
                drag.lastX = px;
                drag.lastY = py;
                op_push(out, "window.move %d %d", dx, dy);
                if (!drag.snapped) {
                    if (py <= 6) { op_push(out, "snap.top"); drag.snapped = 1; }
                    else if (px <= 6) { op_push(out, "snap.left"); drag.snapped = 1; }
                    else if (px >= sc.w - 6) { op_push(out, "snap.right"); drag.snapped = 1; }
                }
            } else if (drag.mode == DRAG_RESIZE) {
                int dx = px - drag.lastX, dy = py - drag.lastY;
                drag.lastX = px;
                drag.lastY = py;
                op_push(out, "resize %s %d %d", drag.edge, dx, dy);
            } else if (drag.mode == DRAG_SPLITTER) {
                bwre_layout(&sc, out->ratios, &Lc);
                const BwreSplit* sp = find_split(&Lc, drag.sid);
                if (sp) {
                    int pos = sp->axis == 'h' ? px - sp->rect.x : py - sp->rect.y;
                    int ratio = clamp(fdiv(1000 * pos + fdiv(sp->avail, 2), sp->avail), 200, 800);
                    int sid = atoi(drag.sid);
                    if (sid >= 0 && sid < BWRE_MAX_SPLITS + 2) out->ratios[sid] = ratio;
                    op_push(out, "splitter %s %d", drag.sid, ratio);
                }
            } else {
                bwre_layout(&sc, out->ratios, &Lc);
                bwre_hit_test(&sc, &Lc, px, py, out->state, out->menu, tok, sizeof tok);
                if (!haveHover || strcmp(tok, prev) != 0) {
                    haveHover = 1;
                    snprintf(prev, sizeof prev, "%s", tok);
                    op_push(out, "hover %s", tok);
                }
            }
        } else if (!strcmp(x->type, "up")) {
            if (drag.mode) {
                op_push(out, "%s.end", drag.mode == DRAG_MOVE ? "drag" : (drag.mode == DRAG_RESIZE ? "resize" : "splitter"));
                drag.mode = DRAG_NONE;
            }
        } else if (!strcmp(x->type, "dbl")) {
            bwre_layout(&sc, out->ratios, &Lc);
            bwre_hit_test(&sc, &Lc, px, py, out->state, out->menu, tok, sizeof tok);
            if (!strcmp(tok, "caption") || !strcmp(tok, "tabstrip")) {
                if (!strcmp(out->state, "maximized")) {
                    snprintf(out->state, sizeof out->state, "normal");
                    op_push(out, "restore");
                } else {
                    snprintf(out->state, sizeof out->state, "maximized");
                    op_push(out, "maximize");
                }
            }
        } else if (!strcmp(x->type, "key")) {
            if (!strcmp(x->a, "Escape") && out->menu) {
                out->menu = 0;
                op_push(out, "menu.close");
            } else if (!strcmp(x->a, "F11")) {
                if (!strcmp(out->state, "maximized")) {
                    snprintf(out->state, sizeof out->state, "normal");
                    op_push(out, "restore");
                } else {
                    snprintf(out->state, sizeof out->state, "maximized");
                    op_push(out, "maximize");
                }
            }
        }
    }

    bwre_layout(&sc, out->ratios, &out->layout);
}

/* ---------- canonical output ---------- */

void bwre_emit(const BwreScene* sc, const BwreEvent* ev, int nev, const char* lang, FILE* out) {
    BwreRun run;

    bwre_run(sc, ev, nev, &run);
    fprintf(out, "%s %s\n", BWRE_SPEC, lang);
    for (int i = 0; i < run.layout.nrects; i++) {
        const BwreRect* r = &run.layout.rects[i];
        fprintf(out, "L %s %s %d %d %d %d\n", r->id, r->role, r->x, r->y, r->w, r->h);
    }
    for (int i = 0; i < run.nhits; i++)
        fprintf(out, "H %d %d %s\n", sc->hits[i][0], sc->hits[i][1], run.hits[i]);
    for (int i = 0; i < run.nops; i++)
        fprintf(out, "O %s\n", run.ops[i]);
    fprintf(out, "S active=%d state=%s tab=%d menu=%d ratios=",
            run.active ? 1 : 0, run.state, run.activeTab, run.menu ? 1 : 0);
    if (run.layout.nsplits == 0) {
        fputs("-", out);
    } else {
        for (int i = 0; i < run.layout.nsplits; i++) {
            const BwreSplit* s = &run.layout.splits[i];
            int sid = atoi(s->id);
            int ratio = (sid >= 0 && sid < BWRE_MAX_SPLITS + 2 && run.ratios[sid] >= 0)
                            ? run.ratios[sid] : s->ratio;
            fprintf(out, "%s%s:%d", i ? ";" : "", s->id, ratio);
        }
    }
    fputs("\nEND\n", out);
}

/* ---------- optional SVG rendering ---------- */

static void svg_esc(FILE* out, const char* s) {
    for (; *s; s++) {
        if (*s == '&') fputs("&amp;", out);
        else if (*s == '<') fputs("&lt;", out);
        else if (*s == '>') fputs("&gt;", out);
        else fputc(*s, out);
    }
}

static const char* role_fill(const BwreScene* sc, const BwreRect* r) {
    if (!strcmp(r->role, "frame")) return sc->bg;
    if (!strcmp(r->role, "titlebar") || !strcmp(r->role, "tabstrip")) return sc->chrome;
    if (!strcmp(r->role, "statusbar")) return sc->chrome;
    if (!strcmp(r->role, "panel")) return sc->panel;
    if (!strcmp(r->role, "panelheader")) return sc->panelHeader;
    if (!strcmp(r->role, "splitter")) return sc->border;
    if (!strcmp(r->role, "tab")) return sc->tabActive;
    if (!strcmp(r->role, "tabclose")) return sc->tabActive;
    if (!strcmp(r->role, "menu") || !strcmp(r->role, "menuitem")) return sc->panel;
    if (!strcmp(r->role, "button")) return sc->chrome;
    return sc->bg;
}

void bwre_svg(const BwreScene* sc, const BwreRun* run, FILE* out) {
    fprintf(out, "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" "
                 "font-family=\"Segoe UI, sans-serif\">\n", sc->w, sc->h);
    for (int i = 0; i < run->layout.nrects; i++) {
        const BwreRect* r = &run->layout.rects[i];
        if (r->w <= 0 || r->h <= 0) continue;
        fprintf(out, "<rect x=\"%d\" y=\"%d\" width=\"%d\" height=\"%d\" fill=\"%s\"",
                r->x, r->y, r->w, r->h, role_fill(sc, r));
        if (!strcmp(r->role, "frame"))
            fprintf(out, " stroke=\"%s\" stroke-width=\"1\"", sc->border);
        fputs("/>\n", out);
    }
    fprintf(out, "<text x=\"12\" y=\"%d\" fill=\"%s\" font-size=\"13\">", sc->titleH / 2 + 5, sc->text);
    svg_esc(out, sc->title);
    fputs("</text>\n", out);
    for (int i = 0; i < run->layout.nrects; i++) {
        const BwreRect* r = &run->layout.rects[i];
        if (strcmp(r->role, "tab") && strcmp(r->role, "menuitem")) continue;
        fprintf(out, "<text x=\"%d\" y=\"%d\" fill=\"%s\" font-size=\"12\">",
                r->x + 10, r->y + r->h / 2 + 4, sc->text);
        if (!strcmp(r->role, "tab")) {
            int idx = atoi(r->id + 4);
            if (idx >= 0 && idx < sc->ntabs) svg_esc(out, sc->tabs[idx]);
        } else {
            int idx = atoi(r->id + 5);
            if (idx >= 0 && idx < sc->nmenu) svg_esc(out, sc->menuItems[idx]);
        }
        fputs("</text>\n", out);
    }
    fputs("</svg>\n", out);
}

/* ---------- file helper ---------- */

char* bwre_read_file(const char* path) {
    FILE* f = fopen(path, "rb");
    long n;
    char* buf;
    size_t got;
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    n = ftell(f);
    if (n < 0) { fclose(f); return NULL; }
    if (fseek(f, 0, SEEK_SET) != 0) { fclose(f); return NULL; }
    buf = (char*)malloc((size_t)n + 1);
    if (!buf) { fclose(f); return NULL; }
    got = fread(buf, 1, (size_t)n, f);
    buf[got] = 0;
    fclose(f);
    return buf;
}
