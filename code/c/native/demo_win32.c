/* demo_win32.c - BWRE/1 native Win32 frameless window demo (C, MinGW).
 *
 * Everything is self-rendered: the app paints its own title bar, tab strip,
 * docked panels, splitters and status bar, hit-tests every pixel itself and
 * implements move / 8-way resize / minimize / maximize / close.
 *
 * Build (from the repo root):
 *   gcc -std=c99 -O1 -Wall -Wextra -o code\c\native\bwre_native.exe ^
 *       code\c\native\demo_win32.c code\c\bwre.c -lgdi32 -luser32
 * Run:
 *   code\c\native\bwre_native.exe [--exit-after <ms>]
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../bwre.h"

/* The demo scene: one vertical split (editor area / console) whose upper part
 * is a horizontal split (explorer / editor), exactly what the engine lays out. */
static const char* kSceneText =
    "scene demo 980 640 1 normal 1 \"BWRE native C demo\"\n"
    "theme titleH=40 tabH=32 panelH=28 statusH=24 splitW=6 btnW=46 radius=8\n"
    "dock 0 v 0.62\n"
    "dock 1 h 0.72\n"
    "dock 2 panel explorer\n"
    "dock 2 panel editor\n"
    "dock 1 panel console\n"
    "tabs 0 \"bwre.c\" 1 \"cli.c\" 2 \"bwre.h\"\n"
    "active 0\n";

static BwreScene g_scene;
static int g_ratios[BWRE_MAX_SPLITS + 2];
static char g_state[16] = "normal";
static int g_dragSplit = 0;          /* splitter number being dragged, 0 = none */
static HFONT g_font;
static HFONT g_fontBold;
static int g_exitAfter = 0;

static COLORREF hexcol(const char* s)
{
    unsigned v = 0;
    if (s[0] == '#') s++;
    sscanf(s, "%x", &v);
    return RGB((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
}

static void fill_rect(HDC dc, const BwreRect* r, COLORREF c)
{
    RECT rc;
    HBRUSH br;
    rc.left = r->x; rc.top = r->y; rc.right = r->x + r->w; rc.bottom = r->y + r->h;
    br = CreateSolidBrush(c);
    FillRect(dc, &rc, br);
    DeleteObject(br);
}

static void text_at(HDC dc, const BwreRect* r, const char* s, COLORREF c, UINT fmt, int pad, HFONT font)
{
    wchar_t w[512];
    RECT rc;
    MultiByteToWideChar(CP_UTF8, 0, s, -1, w, 512);
    rc.left = r->x + pad; rc.top = r->y;
    rc.right = r->x + r->w - pad; rc.bottom = r->y + r->h;
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, c);
    SelectObject(dc, font);
    DrawTextW(dc, w, -1, &rc, fmt);
}

/* Button glyphs are drawn with GDI primitives so the demo needs no icon font:
 * 0 = minimize bar, 1 = maximize square, 2 = close cross. */
static void glyph(HDC dc, const BwreRect* r, int kind, COLORREF c)
{
    int cx = r->x + r->w / 2, cy = r->y + r->h / 2;
    HPEN pen = CreatePen(PS_SOLID, 1, c);
    HGDIOBJ oldPen = SelectObject(dc, pen);
    HGDIOBJ oldBrush = SelectObject(dc, GetStockObject(NULL_BRUSH));
    if (kind == 0) {
        MoveToEx(dc, cx - 5, cy, NULL);
        LineTo(dc, cx + 6, cy);
    } else if (kind == 1) {
        Rectangle(dc, cx - 5, cy - 4, cx + 6, cy + 5);
    } else {
        MoveToEx(dc, cx - 4, cy - 4, NULL); LineTo(dc, cx + 5, cy + 5);
        MoveToEx(dc, cx + 4, cy - 4, NULL); LineTo(dc, cx - 5, cy + 5);
    }
    SelectObject(dc, oldBrush);
    SelectObject(dc, oldPen);
    DeleteObject(pen);
}

static void paint(HWND hwnd)
{
    PAINTSTRUCT ps;
    HDC dc0 = BeginPaint(hwnd, &ps);
    RECT cr;
    HDC dc;
    HBITMAP bmp;
    HGDIOBJ oldBmp;
    BwreLayout L;
    int i, w, h;

    GetClientRect(hwnd, &cr);
    w = cr.right; h = cr.bottom;
    dc = CreateCompatibleDC(dc0);
    bmp = CreateCompatibleBitmap(dc0, w, h);
    oldBmp = SelectObject(dc, bmp);

    g_scene.w = w;
    g_scene.h = h;
    bwre_layout(&g_scene, g_ratios, &L);

    fill_rect(dc, &(BwreRect){ .id = "frame", .role = "frame", .x = 0, .y = 0, .w = w, .h = h },
              hexcol(g_scene.bg));

    for (i = 0; i < L.nrects; i++) {
        const BwreRect* r = &L.rects[i];
        const char* role = r->role;
        if (!strcmp(role, "frame")) continue;
        if (!strcmp(role, "titlebar")) fill_rect(dc, r, hexcol(g_scene.chrome));
        else if (!strcmp(role, "button")) fill_rect(dc, r, hexcol(g_scene.chrome));
        else if (!strcmp(role, "tabstrip")) fill_rect(dc, r, hexcol(g_scene.bg));
        else if (!strcmp(role, "statusbar")) fill_rect(dc, r, hexcol(g_scene.chrome));
        else if (!strcmp(role, "docarea")) fill_rect(dc, r, hexcol(g_scene.bg));
        else if (!strcmp(role, "panel")) fill_rect(dc, r, hexcol(g_scene.panel));
        else if (!strcmp(role, "panelheader")) fill_rect(dc, r, hexcol(g_scene.panelHeader));
        else if (!strcmp(role, "splitter")) fill_rect(dc, r, hexcol(g_scene.border));
        else if (!strcmp(role, "tab")) {
            int idx = atoi(r->id + 4);
            int active = (idx == g_scene.activeTab);
            fill_rect(dc, r, hexcol(active ? g_scene.tabActive : g_scene.tabIdle));
            if (idx >= 0 && idx < g_scene.ntabs) {
                BwreRect tr = *r;
                tr.x += 12; tr.w -= 28;
                text_at(dc, &tr, g_scene.tabs[idx],
                        active ? hexcol(g_scene.text) : hexcol("#9a9a9a"),
                        DT_LEFT | DT_VCENTER | DT_SINGLELINE, 0, g_font);
            }
            if (active) {
                BwreRect line = *r;
                line.y = r->y + r->h - 2;
                line.h = 2;
                fill_rect(dc, &line, hexcol(g_scene.accent));
            }
        }
    }

    /* title text */
    {
        BwreRect tb;
        tb.x = 0; tb.y = 0; tb.w = w - 3 * g_scene.btnW; tb.h = g_scene.titleH;
        text_at(dc, &tb, g_scene.title, hexcol(g_scene.text),
                DT_LEFT | DT_VCENTER | DT_SINGLELINE, 14, g_fontBold);
    }

    /* window buttons */
    for (i = 0; i < L.nrects; i++) {
        const BwreRect* r = &L.rects[i];
        if (!strcmp(r->id, "button.min")) glyph(dc, r, 0, hexcol(g_scene.text));
        else if (!strcmp(r->id, "button.max")) glyph(dc, r, 1, hexcol(g_scene.text));
        else if (!strcmp(r->id, "button.close")) glyph(dc, r, 2, hexcol("#e8e8e8"));
        else if (!strcmp(r->role, "panelheader")) {
            BwreRect pr = *r;
            pr.x += 12; pr.w -= 12;
            text_at(dc, &pr, r->id + 12, hexcol(g_scene.text),
                    DT_LEFT | DT_VCENTER | DT_SINGLELINE, 0, g_fontBold);
        } else if (!strcmp(r->role, "splitter")) {
            BwreRect dot = *r;
            int n;
            for (n = 0; n < 3; n++) {
                if (r->w > r->h) {
                    dot.x = r->x + r->w / 2 - 9 + n * 8;
                    dot.y = r->y + r->h / 2 - 1;
                } else {
                    dot.x = r->x + r->w / 2 - 1;
                    dot.y = r->y + r->h / 2 - 9 + n * 8;
                }
                dot.w = 3; dot.h = 3;
                fill_rect(dc, &dot, hexcol("#5a5a5a"));
            }
        } else if (!strcmp(r->id, "tabclose.0") || !strcmp(r->id, "tabclose.1") ||
                   !strcmp(r->id, "tabclose.2")) {
            int idx = atoi(r->id + 9);
            if (idx == g_scene.activeTab) glyph(dc, r, 2, hexcol("#8a8a8a"));
        }
    }

    /* status bar */
    {
        BwreRect sb;
        sb.x = 0; sb.y = h - g_scene.statusH; sb.w = w; sb.h = g_scene.statusH;
        text_at(dc, &sb,
                "BWRE/1  |  C + Win32  |  self-rendered chrome  |  8-way resize  |  drag to move  |  double-click title to maximize",
                hexcol("#8f8f8f"), DT_LEFT | DT_VCENTER | DT_SINGLELINE, 14, g_font);
    }

    BitBlt(dc0, 0, 0, w, h, dc, 0, 0, SRCCOPY);
    SelectObject(dc, oldBmp);
    DeleteObject(bmp);
    DeleteDC(dc);
    EndPaint(hwnd, &ps);
}

static void toggle_max(HWND hwnd)
{
    if (!strcmp(g_state, "maximized")) {
        ShowWindow(hwnd, SW_RESTORE);
        strcpy(g_state, "normal");
    } else {
        ShowWindow(hwnd, SW_MAXIMIZE);
        strcpy(g_state, "maximized");
    }
    InvalidateRect(hwnd, NULL, FALSE);
}

static void remove_tab(int idx)
{
    if (idx < 0 || idx >= g_scene.ntabs) return;
    memmove(&g_scene.tabs[idx], &g_scene.tabs[idx + 1],
            (size_t)(g_scene.ntabs - idx - 1) * sizeof(g_scene.tabs[0]));
    g_scene.ntabs--;
    if (g_scene.activeTab >= g_scene.ntabs) g_scene.activeTab = g_scene.ntabs - 1;
    if (g_scene.activeTab < 0) g_scene.activeTab = 0;
}

static LRESULT CALLBACK wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    switch (msg) {
    case WM_CREATE:
        if (g_exitAfter > 0) SetTimer(hwnd, 1, (UINT)g_exitAfter, NULL);
        return 0;

    case WM_TIMER:
        if (wp == 1) DestroyWindow(hwnd);
        return 0;

    case WM_ERASEBKGND:
        return 1;

    case WM_SIZE:
        g_scene.w = LOWORD(lp);
        g_scene.h = HIWORD(lp);
        InvalidateRect(hwnd, NULL, FALSE);
        return 0;

    case WM_PAINT:
        paint(hwnd);
        return 0;

    /* Hit-testing is the engine's job: it returns a token per pixel and the
     * demo maps it onto the Win32 non-client codes.  Resize borders only
     * exist while the window is normal (the engine enforces that too). */
    case WM_NCHITTEST: {
        POINT p;
        BwreLayout L;
        char tok[BWRE_IDLEN];
        const char* t;
        p.x = GET_X_LPARAM(lp);
        p.y = GET_Y_LPARAM(lp);
        ScreenToClient(hwnd, &p);
        bwre_layout(&g_scene, g_ratios, &L);
        t = bwre_hit_test(&g_scene, &L, p.x, p.y, g_state, g_scene.menuOpen, tok, sizeof tok);
        if (!strcmp(t, "caption") || !strcmp(t, "tabstrip")) return HTCAPTION;
        if (!strcmp(t, "resize.nw")) return HTTOPLEFT;
        if (!strcmp(t, "resize.ne")) return HTTOPRIGHT;
        if (!strcmp(t, "resize.sw")) return HTBOTTOMLEFT;
        if (!strcmp(t, "resize.se")) return HTBOTTOMRIGHT;
        if (!strcmp(t, "resize.n")) return HTTOP;
        if (!strcmp(t, "resize.s")) return HTBOTTOM;
        if (!strcmp(t, "resize.w")) return HTLEFT;
        if (!strcmp(t, "resize.e")) return HTRIGHT;
        return HTCLIENT;
    }

    case WM_LBUTTONDOWN: {
        int x = GET_X_LPARAM(lp), y = GET_Y_LPARAM(lp);
        BwreLayout L;
        char tok[BWRE_IDLEN];
        const char* t;
        bwre_layout(&g_scene, g_ratios, &L);
        t = bwre_hit_test(&g_scene, &L, x, y, g_state, g_scene.menuOpen, tok, sizeof tok);
        if (!strcmp(t, "button.close")) { DestroyWindow(hwnd); return 0; }
        if (!strcmp(t, "button.min")) { ShowWindow(hwnd, SW_MINIMIZE); return 0; }
        if (!strcmp(t, "button.max")) { toggle_max(hwnd); return 0; }
        if (!strncmp(t, "tabclose.", 9)) {
            remove_tab(atoi(t + 9));
            InvalidateRect(hwnd, NULL, FALSE);
            return 0;
        }
        if (!strncmp(t, "tab.", 4)) {
            g_scene.activeTab = atoi(t + 4);
            InvalidateRect(hwnd, NULL, FALSE);
            return 0;
        }
        if (!strncmp(t, "splitter.", 9)) {
            g_dragSplit = atoi(t + 9);
            SetCapture(hwnd);
            return 0;
        }
        return 0;
    }

    case WM_MOUSEMOVE: {
        int x = GET_X_LPARAM(lp), y = GET_Y_LPARAM(lp);
        if (g_dragSplit > 0) {
            BwreLayout L;
            int i;
            bwre_layout(&g_scene, g_ratios, &L);
            for (i = 0; i < L.nsplits; i++) {
                BwreSplit* sp = &L.splits[i];
                if (atoi(sp->id) != g_dragSplit) continue;
                {
                    int pos = (sp->axis == 'h') ? x - sp->rect.x : y - sp->rect.y;
                    int ratio = (1000 * pos + sp->avail / 2) / sp->avail;
                    if (ratio < 200) ratio = 200;
                    if (ratio > 800) ratio = 800;
                    g_ratios[g_dragSplit] = ratio;
                }
                break;
            }
            InvalidateRect(hwnd, NULL, FALSE);
        }
        return 0;
    }

    case WM_LBUTTONUP:
        if (g_dragSplit > 0) {
            g_dragSplit = 0;
            ReleaseCapture();
        }
        return 0;

    case WM_KEYDOWN:
        if (wp == VK_F11) { toggle_max(hwnd); return 0; }
        if (wp == VK_ESCAPE) { DestroyWindow(hwnd); return 0; }
        return 0;

    case WM_DESTROY:
        KillTimer(hwnd, 1);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int main(int argc, char** argv)
{
    WNDCLASSEXW wc;
    HWND hwnd;
    MSG msg;
    int i, sw, sh;
    NONCLIENTMETRICSW ncm;
    HDC screen;

    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--exit-after") && i + 1 < argc) g_exitAfter = atoi(argv[++i]);
    }

    bwre_scene_init(&g_scene);
    if (bwre_parse_scene_text(&g_scene, kSceneText) != 0) {
        fprintf(stderr, "scene parse failed\n");
        return 1;
    }
    for (i = 0; i < BWRE_MAX_SPLITS + 2; i++) g_ratios[i] = -1;
    {
        BwreLayout L;
        bwre_layout(&g_scene, g_ratios, &L);
        for (i = 0; i < L.nsplits; i++) {
            int id = atoi(L.splits[i].id);
            if (id >= 0 && id < BWRE_MAX_SPLITS + 2) g_ratios[id] = L.splits[i].ratio;
        }
    }

    ncm.cbSize = sizeof(ncm);
    SystemParametersInfoW(SPI_GETNONCLIENTMETRICS, sizeof(ncm), &ncm, 0);
    g_font = CreateFontIndirectW(&ncm.lfMessageFont);
    g_fontBold = CreateFontW(-14, 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET,
                             OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                             DEFAULT_PITCH | FF_DONTCARE, L"Segoe UI");

    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = wndproc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.hCursor = LoadCursorW(NULL, IDC_ARROW);
    wc.hbrBackground = NULL;
    wc.lpszClassName = L"BwreNativeDemoC";
    if (!RegisterClassExW(&wc)) {
        fprintf(stderr, "RegisterClassEx failed\n");
        return 1;
    }

    screen = GetDC(NULL);
    sw = GetDeviceCaps(screen, HORZRES);
    sh = GetDeviceCaps(screen, VERTCAPS);
    ReleaseDC(NULL, screen);
    if (sh <= 0) sh = 800;

    hwnd = CreateWindowExW(WS_EX_APPWINDOW, wc.lpszClassName, L"BWRE native C demo",
                           WS_POPUP,
                           (sw - 980) / 2, (sh - 640) / 2, 980, 640,
                           NULL, NULL, wc.hInstance, NULL);
    if (!hwnd) {
        fprintf(stderr, "CreateWindowEx failed\n");
        return 1;
    }
    ShowWindow(hwnd, SW_SHOW);
    UpdateWindow(hwnd);
    printf("window ready hwnd=%p size=%dx%d\n", (void*)hwnd, 980, 640);
    fflush(stdout);

    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return 0;
}
