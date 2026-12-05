/* cli.c — thin command line front end for the BWRE/1 C engine. */
#include "bwre.h"

#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

/* Built-in scene used by --self-test: a two-panel dock with one tab. */
static const char* SELFTEST_SCENE =
    "scene selftest 640 420 1.0 normal 1 \"BWRE self test\"\n"
    "theme titleH=32 tabH=28 panelH=24 statusH=20 splitW=4 btnW=38\n"
    "dock 0 v 0.7\n"
    "dock 1 panel canvas\n"
    "dock 1 panel console\n"
    "tabs 1 \"selftest.bwre\"\n"
    "active 0\n"
    "menu 0 0\n"
    "hits 3\n"
    "hit 2 2\n"
    "hit 320 16\n"
    "hit 320 300\n";

static const char* SELFTEST_EVENTS =
    "down 320 300\n"
    "up 320 300\n"
    "dbl 320 16\n";

static int self_test(void) {
    BwreScene sc;
    BwreEvent ev[BWRE_MAX_EVENTS];
    BwreRun run;
    int nev;

    if (bwre_parse_scene_text(&sc, SELFTEST_SCENE) != 0) {
        fputs("self-test: scene parse failed\n", stderr);
        return 1;
    }
    nev = bwre_parse_events_text(ev, BWRE_MAX_EVENTS, SELFTEST_EVENTS);
    bwre_run(&sc, ev, nev, &run);

    /* structural invariants the layout must always satisfy */
    if (run.layout.nrects < 12) { fputs("self-test: too few rects\n", stderr); return 1; }
    if (run.layout.nsplits != 1) { fputs("self-test: expected one splitter\n", stderr); return 1; }
    if (strcmp(run.layout.rects[0].id, "frame") || run.layout.rects[0].w != 640) {
        fputs("self-test: frame rect wrong\n", stderr);
        return 1;
    }
    if (run.nhits != 3) { fputs("self-test: hit count wrong\n", stderr); return 1; }
    if (!run.nops) { fputs("self-test: no operations\n", stderr); return 1; }

    bwre_emit(&sc, ev, nev, "c", stdout);
    return 0;
}

int main(int argc, char** argv) {
    const char* scenePath = NULL;
    const char* eventsPath = NULL;
    const char* svgPath = NULL;
    const char* lang = "c";
    char* sceneText;
    char* eventsText = NULL;
    BwreScene sc;
    BwreEvent ev[BWRE_MAX_EVENTS];
    int nev = 0;

#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);  /* canonical output is LF only */
#endif
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--scene") && i + 1 < argc) scenePath = argv[++i];
        else if (!strcmp(argv[i], "--events") && i + 1 < argc) eventsPath = argv[++i];
        else if (!strcmp(argv[i], "--lang") && i + 1 < argc) lang = argv[++i];
        else if (!strcmp(argv[i], "--svg") && i + 1 < argc) svgPath = argv[++i];
        else if (!strcmp(argv[i], "--self-test")) return self_test();
    }
    if (!scenePath) {
        fputs("usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]"
              " [--svg <path.svg>] | --self-test\n", stderr);
        return 2;
    }
    sceneText = bwre_read_file(scenePath);
    if (!sceneText) {
        fprintf(stderr, "bwre: cannot read %s\n", scenePath);
        return 2;
    }
    if (bwre_parse_scene_text(&sc, sceneText) != 0) {
        fprintf(stderr, "bwre: bad scene %s\n", scenePath);
        free(sceneText);
        return 2;
    }
    free(sceneText);
    if (eventsPath) {
        eventsText = bwre_read_file(eventsPath);
        if (!eventsText) {
            fprintf(stderr, "bwre: cannot read %s\n", eventsPath);
            return 2;
        }
        nev = bwre_parse_events_text(ev, BWRE_MAX_EVENTS, eventsText);
        free(eventsText);
    }
    if (svgPath) {
        BwreRun run;
        FILE* f;
        bwre_run(&sc, ev, nev, &run);
        f = fopen(svgPath, "wb");
        if (!f) {
            fprintf(stderr, "bwre: cannot write %s\n", svgPath);
            return 2;
        }
        bwre_svg(&sc, &run, f);
        fclose(f);
    }
    bwre_emit(&sc, ev, nev, lang, stdout);
    return 0;
}
