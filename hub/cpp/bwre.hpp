// bwre.hpp — BWRE/1 engine for C++17: parse scene, integer layout, hit-test,
// interaction state machine and the canonical text form.
#pragma once

#include <cstdio>
#include <string>
#include <vector>

namespace bwre {

extern const char* const kSpec;
constexpr int kMinChild = 120;
constexpr int kResize = 6;

struct Rect {
    std::string id;
    std::string role;
    int x = 0, y = 0, w = 0, h = 0;
};

// One split node's runtime record: the split box, the splitter box and the
// available axis size the permille ratio applies to.
struct Split {
    std::string id;
    char axis = 'h';
    int ratio = 0;
    Rect rect;
    Rect sRect;
    int avail = 0;
};

// Dock tree node: kind 0 = panel leaf, kind 1 = split with two children.
struct Node {
    int kind = 0;
    std::string name;
    char axis = 'h';
    int ratio = 0;
    int child[2] = {-1, -1};
    int nchild = 0;
};

struct Scene {
    std::string id = "scene";
    int w = 800, h = 600;
    std::string dpi = "1";
    std::string state = "normal";
    int active = 1;
    std::string title = "BWRE";

    // theme: six numeric metrics drive layout, colours are for painting
    int titleH = 40, tabH = 32, panelH = 28, statusH = 24, splitW = 6, btnW = 46, radius = 8;
    std::string bg = "#1b1b1b", chrome = "#2b2b2b", border = "#0e0e0e", text = "#d6d6d6";
    std::string accent = "#2d7ff9", panel = "#232323", panelHeader = "#2f2f2f";
    std::string tabActive = "#3a3a3a", tabIdle = "#262626", btnHover = "#3f3f3f";

    std::vector<Node> nodes;
    int root = -1;

    std::vector<std::string> tabs;
    int activeTab = 0;

    int menuOpen = 0;
    std::vector<std::string> menuItems;

    std::vector<std::pair<int, int>> hits;
};

struct Event {
    std::string type;
    std::string a, b, c;
};

struct Layout {
    std::vector<Rect> rects;
    std::vector<Split> splits;
};

struct Run {
    Layout layout;                  // final layout, after all events
    std::vector<std::string> hits;  // tokens against the initial layout
    std::vector<std::string> ops;   // operations in event order
    int active = 1;
    std::string state = "normal";
    int activeTab = 0;
    int menu = 0;
    std::vector<int> ratios;        // by splitter number, -1 when absent
};

// "0.72" -> 720 by decimal-string parsing, never by float rounding.
int permille(const std::string& s);

Scene parseScene(const std::string& text);
std::vector<Event> parseEvents(const std::string& text);

// ratios empty => use the ratios stored in the dock nodes.
Layout layout(const Scene& sc, const std::vector<int>& ratios = std::vector<int>());

// state/menuOpen are runtime values; the scene's own values are only defaults.
std::string hitTest(const Scene& sc, const Layout& L, int x, int y,
                    const std::string& state, int menuOpen);

Run run(const Scene& sc, const std::vector<Event>& events);
void emit(const Scene& sc, const std::vector<Event>& events, const std::string& lang, FILE* out);
void svg(const Scene& sc, const Run& r, FILE* out);

std::string readFile(const std::string& path);

}  // namespace bwre
