/* bwre.h — BWRE/1 (Built-in Window Rendering Engine) C library.
 *
 * Self-rendered window engine: parse a scene, compute an integer layout,
 * hit-test points, run the interaction state machine and emit the canonical
 * BWRE/1 text form.  All layout math is integer/permille (720 == 0.72).
 */
#ifndef BWRE_H
#define BWRE_H

#include <stddef.h>
#include <stdio.h>

#define BWRE_SPEC "BWRE/1"
#define BWRE_MIN_CHILD 120
#define BWRE_RESIZE 6

#define BWRE_MAX_NODES 64
#define BWRE_MAX_TABS 32
#define BWRE_MAX_MENU 16
#define BWRE_MAX_HITS 64
#define BWRE_MAX_EVENTS 128
#define BWRE_MAX_RECTS 256
#define BWRE_MAX_SPLITS 32
#define BWRE_MAX_OPS 256
#define BWRE_IDLEN 64
#define BWRE_ROLELEN 16
#define BWRE_LABELLEN 128
#define BWRE_OPLEN 128
#define BWRE_LINE_MAX 8192

typedef struct {
    char id[BWRE_IDLEN];
    char role[BWRE_ROLELEN];
    int x, y, w, h;
} BwreRect;

/* A split node's runtime record: the child box, the splitter box and the
 * available axis size the permille ratio is applied to. */
typedef struct {
    char id[16];
    char axis;          /* 'h' or 'v' */
    int ratio;          /* permille, 200..800 after clamping */
    BwreRect rect;      /* the whole split box */
    BwreRect sRect;     /* the splitter box */
    int avail;          /* axis size minus splitW */
} BwreSplit;

/* Dock tree node. kind 0 = panel leaf, 1 = split. */
typedef struct {
    int kind;
    char name[BWRE_LABELLEN];
    char axis;
    int ratio;
    int child[2];
    int nchild;
} BwreNode;

typedef struct {
    char id[BWRE_LABELLEN];
    int w, h;
    char dpi[32];
    char state[16];         /* normal | maximized | minimized */
    int active;
    char title[BWRE_LABELLEN];

    /* theme: the six numeric metrics drive layout, the colours are for painting */
    int titleH, tabH, panelH, statusH, splitW, btnW, radius;
    char bg[16], chrome[16], border[16], text[16], accent[16], panel[16];
    char panelHeader[16], tabActive[16], tabIdle[16], btnHover[16];

    BwreNode nodes[BWRE_MAX_NODES];
    int nnodes;
    int root;               /* node index of the dock root, -1 when absent */

    char tabs[BWRE_MAX_TABS][BWRE_LABELLEN];
    int ntabs;
    int activeTab;

    int menuOpen;
    char menuItems[BWRE_MAX_MENU][BWRE_LABELLEN];
    int nmenu;

    int hits[BWRE_MAX_HITS][2];
    int nhits;
} BwreScene;

typedef struct {
    char type[8];
    char a[BWRE_LABELLEN], b[BWRE_LABELLEN], c[BWRE_LABELLEN];
} BwreEvent;

typedef struct {
    BwreRect rects[BWRE_MAX_RECTS];
    int nrects;
    BwreSplit splits[BWRE_MAX_SPLITS];
    int nsplits;
} BwreLayout;

typedef struct {
    BwreLayout layout;                          /* final layout (after events) */
    char hits[BWRE_MAX_HITS][BWRE_IDLEN];       /* initial-layout hit tokens */
    int nhits;
    char ops[BWRE_MAX_OPS][BWRE_OPLEN];         /* operations in event order */
    int nops;
    int active;
    char state[16];
    int activeTab;
    int menu;
    int ratios[BWRE_MAX_SPLITS + 2];            /* by splitter number, -1 absent */
} BwreRun;

/* "0.72" -> 720, by decimal-string parsing (no float rounding). */
int bwre_permille(const char* s);

void bwre_scene_init(BwreScene* sc);
int bwre_parse_scene_text(BwreScene* sc, const char* text);     /* 0 = ok */
int bwre_parse_events_text(BwreEvent* ev, int max, const char* text);

/* ratios may be NULL; otherwise ratios[k] overrides splitter k's ratio. */
void bwre_layout(const BwreScene* sc, const int* ratios, BwreLayout* out);

/* Returns out.  state/menuOpen are the runtime values, not the scene's. */
const char* bwre_hit_test(const BwreScene* sc, const BwreLayout* L, int x, int y,
                          const char* state, int menuOpen, char* out, size_t cap);

void bwre_run(const BwreScene* sc, const BwreEvent* ev, int nev, BwreRun* out);

/* Canonical BWRE/1 text (section 8 of the spec). */
void bwre_emit(const BwreScene* sc, const BwreEvent* ev, int nev, const char* lang, FILE* out);

/* Minimal SVG rendering of a completed run (optional --svg support). */
void bwre_svg(const BwreScene* sc, const BwreRun* run, FILE* out);

char* bwre_read_file(const char* path);   /* malloc'd, NUL terminated, NULL on error */

#endif /* BWRE_H */
