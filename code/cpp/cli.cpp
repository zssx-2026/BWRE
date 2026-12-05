// cli.cpp — thin command line front end for the BWRE/1 C++ engine.
#include "bwre.hpp"

#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

namespace {

// Built-in scene used by --self-test: a two-panel dock with one tab.
const char* kSelfTestScene =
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

const char* kSelfTestEvents =
    "down 320 300\n"
    "up 320 300\n"
    "dbl 320 16\n";

int selfTest() {
    const bwre::Scene sc = bwre::parseScene(kSelfTestScene);
    const std::vector<bwre::Event> ev = bwre::parseEvents(kSelfTestEvents);
    const bwre::Run r = bwre::run(sc, ev);
    if (r.layout.rects.size() < 12) { std::fputs("self-test: too few rects\n", stderr); return 1; }
    if (r.layout.splits.size() != 1) { std::fputs("self-test: expected one splitter\n", stderr); return 1; }
    if (r.layout.rects[0].id != "frame" || r.layout.rects[0].w != 640) {
        std::fputs("self-test: frame rect wrong\n", stderr);
        return 1;
    }
    if (r.hits.size() != 3) { std::fputs("self-test: hit count wrong\n", stderr); return 1; }
    if (r.ops.empty()) { std::fputs("self-test: no operations\n", stderr); return 1; }
    bwre::emit(sc, ev, "cpp", stdout);
    return 0;
}

}  // namespace

int main(int argc, char** argv) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);  // canonical output is LF only
#endif
    const char* scenePath = nullptr;
    const char* eventsPath = nullptr;
    const char* svgPath = nullptr;
    std::string lang = "cpp";

    for (int i = 1; i < argc; i++) {
        if (!std::strcmp(argv[i], "--scene") && i + 1 < argc) scenePath = argv[++i];
        else if (!std::strcmp(argv[i], "--events") && i + 1 < argc) eventsPath = argv[++i];
        else if (!std::strcmp(argv[i], "--lang") && i + 1 < argc) lang = argv[++i];
        else if (!std::strcmp(argv[i], "--svg") && i + 1 < argc) svgPath = argv[++i];
        else if (!std::strcmp(argv[i], "--self-test")) return selfTest();
    }
    if (!scenePath) {
        std::fputs("usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]"
                   " [--svg <path.svg>] | --self-test\n", stderr);
        return 2;
    }
    const std::string text = bwre::readFile(scenePath);
    if (text.empty()) {
        std::fprintf(stderr, "bwre: cannot read %s\n", scenePath);
        return 2;
    }
    const bwre::Scene sc = bwre::parseScene(text);
    std::vector<bwre::Event> events;
    if (eventsPath) events = bwre::parseEvents(bwre::readFile(eventsPath));

    if (svgPath) {
        const bwre::Run r = bwre::run(sc, events);
        FILE* f = std::fopen(svgPath, "wb");
        if (!f) {
            std::fprintf(stderr, "bwre: cannot write %s\n", svgPath);
            return 2;
        }
        bwre::svg(sc, r, f);
        std::fclose(f);
    }
    bwre::emit(sc, events, lang, stdout);
    return 0;
}
