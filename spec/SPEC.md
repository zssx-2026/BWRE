# BWRE/1 — Built-in Window Rendering Engine specification

> 中文摘要：BWRE/1 定义一套“应用自绘整个窗口”的确定性规范（Adobe 风格：没有系统标题栏，
> 标题栏 / 文档标签 / 停靠面板 / 分隔条 / 状态栏全部由应用自己绘制与命中测试）。
> 规范只有三件事：**布局**（场景 → 矩形列表）、**命中测试**（点 → 区域）、**交互状态机**
> （事件 → 窗口操作）。所有计算使用整数与千分比（permille），任何语言都能逐字节复现输出。
> 原生 GUI 语言在此基础上再把这些矩形真正画到窗口上，并把操作映射为真实的窗口移动/缩放/最小化/最大化/关闭。

This document is normative. The reference implementation lives in spec/reference/engine.mjs,
the golden outputs in spec/golden/, the conformance runner in tools/conformance/run.mjs.

## 0. Model

An Adobe-style window is a **single self-rendered surface**:

    +---------------------------------------------------+  frame (0,0,W,H)
    | titlebar: title .............. [min][max][close] |  titleH
    +---------------------------------------------------+  tabstrip: [tab 0][tab 1]
    | docarea                                           |  tabH
    |  +----------------------------+  +--------------+ |
    |  | panel.documents            |  | panel.layers | |
    |  | (panelheader + body)       |  +--------------+ |
    |  |                            |  | splitter.2   | |
    |  |                            |  +--------------+ |
    |  |                            |  | panel.history| |
    |  +----------------------------+  +--------------+ |
    +---------------------------------------------------+  statusbar
    | status text                                       |
    +---------------------------------------------------+  H

There is **no OS non-client area**. The app paints every pixel, hit-tests every point
itself and implements move / resize / minimize / maximize / close.

## 1. CLI contract

Every implementation accepts exactly these arguments:

    <runner> --scene <path.scene> [--events <path.events>] [--lang <id>]
    <runner> --svg <path.svg> --scene <path.scene> [--events <path.events>]   (optional)
    <runner> --self-test                                                      (optional)

and prints the canonical output (section 8) to stdout. Exit code 0 on success.
The runner may be any shell command (see manifest.json).

## 2. Scene grammar (.scene)

Line oriented, UTF-8, a line starting with # is a comment, blank lines are ignored.
Tokens are separated by whitespace; a token may be double-quoted, where \" is a literal quote.

    scene  <id> <W> <H> <dpi> <normal|maximized|minimized> <active 0|1> "<title>"
    theme  key=value ...                      # see section 3; may appear multiple times
    dock   <depth> <h|v> <ratio>              # split node
    dock   <depth> panel <name>               # leaf node
    tabs   <n> "<title 0>" ... "<title n-1>"
    active <index>                            # active tab, 0-based
    menu   <open 0|1> <n> "<label 0>" ...     # dropdown overlay anchored at (8, titleH)
    hits   <n>
    hit    <x> <y>                            # repeated n times

The dock lines form a depth-first tree: the root has depth 0; a split node at depth d
is followed by its first child at depth d+1 and then its second child at depth d+1.
Any tree shape is allowed; every split has exactly two children.

Ratio is a decimal fraction in [0.2, 0.8], converted to **integer permille**
(0.72 -> 720, 0.5 -> 500, 1 -> 1000) by decimal string parsing, never by float rounding:

    permille(s): strip sign; ip = digits before '.'; fp = first three digits after '.'
                 (right-padded with '0'); return ip*1000 + fp

## 3. Theme tokens

| key | default | meaning |
|---|---|---|
| bg | #1b1b1b | window background |
| chrome | #2b2b2b | title bar / tab strip |
| border | #0e0e0e | outer border |
| text | #d6d6d6 | text |
| accent | #2d7ff9 | accent |
| panel | #232323 | panel body |
| panelHeader | #2f2f2f | panel header |
| tabActive / tabIdle | #3a3a3a / #262626 | tab fill |
| btnHover | #3f3f3f | hover fill |
| radius | 8 | corner radius (rendering only) |
| titleH | 40 | title bar height |
| tabH | 32 | tab strip height |
| panelH | 28 | panel header height |
| statusH | 24 | status bar height |
| splitW | 6 | splitter thickness |
| btnW | 46 | window button width |

Unknown keys are ignored. Numeric tokens are integers. Colours are #rrggbb (rendering only).

## 4. Layout (normative, integer arithmetic)

Constants: MIN_CHILD = 120, RESIZE = 6. All split sizes use

    a = floor((avail * permille + 500) / 1000)      # avail = axis_size - splitW

Emit rects in **exactly this order**:

1. frame / role frame — (0,0,W,H)
2. titlebar / role titlebar — (0,0,W,titleH)
3. button.min, button.max, button.close / role button — (W-3*btnW,0,btnW,titleH), (W-2*btnW,...), (W-btnW,...)
4. tabstrip / role tabstrip — (0,titleH,W,tabH)
5. for each tab i in order: tab.i / role tab, then tabclose.i / role tabclose
6. statusbar / role statusbar — (0,H-statusH,W,statusH)
7. docarea / role docarea — (0,titleH+tabH,W,H-titleH-tabH-statusH)
8. dock traversal of docarea (in order):
   - leaf <name>: panel.<name> / role panel (full rect), then panelheader.<name> / role panelheader (x,y,w,panelH)
   - split axis h (children side by side): avail = w - splitW, a = floor((avail*permille+500)/1000),
     a clamped to [min(MIN_CHILD,avail), avail-min(MIN_CHILD,avail)];
     first child (x,y,a,h), splitter (x+a,y,splitW,h), second child (x+a+splitW,y,avail-a,h)
   - split axis v: same with y/h and avail = h - splitW
   - the splitter rect is emitted **between** the two children, role splitter,
     id splitter.<k>, k = 1,2,3... in emission order (independent of depth)
9. if menu.open: menu / role menu — (8,titleH,200,32*n), then menu.i / role menuitem — (8,titleH+32*i,200,32)

Tab geometry:

    tw = clamp(60 + 7*len(title), 120, 220)      # len = number of Unicode code points
    if (tx + tw > W - 8) tw = max(0, W - 8 - tx)
    tab.i      = (tx, titleH, tw, tabH)
    tabclose.i = (tx + tw - 24, titleH + floor((tabH-16)/2), 16, 16)
    tx(next)   = tx + tw + 2                     # first tx = 8

## 5. Hit-test (normative priority order)

Return the first matching token. Rects are half-open: [x, x+w) x [y, y+h).

1. menu overlay (only if menu open): each menu.i -> menu.<i>; else inside menu -> menu
2. resize border (only if state == normal): within RESIZE px of the window edge, inside the window;
   corners are 6x6; order nw, ne, sw, se, n, s, w, e -> resize.nw ... resize.e
3. window buttons: button.close, button.max, button.min (in that order)
4. tabs: for i = 0..n-1: tabclose.i then tab.i
5. splitters: splitter.<k>
6. panel headers: panelheader.<name>
7. tab strip empty area -> tabstrip
8. title bar -> caption
9. status bar -> statusbar
10. inside frame -> client
11. otherwise -> outside

## 6. Interaction state machine

State: active, state (normal|maximized|minimized), activeTab, menu (0|1),
split ratios as permille per splitter id.

Events (one per line, same tokenizer):

    down <x> <y>      move <x> <y>      up <x> <y>      dbl <x> <y>      key <name>

down:

1. compute the hit token with the **current** layout and state
2. if active == 0 -> set 1, emit activate
3. if the menu is open and the token does not start with menu -> close it, emit menu.close,
   then recompute the token with the menu closed
4. dispatch:
   - caption or tabstrip -> begin move drag, emit drag.start move
   - resize.<edge> -> begin resize drag, emit resize.start <edge>
   - button.min -> state=minimized, emit minimize
   - button.max -> toggle maximized/normal, emit maximize or restore
   - button.close -> emit close
   - tabclose.<i> -> remove tab i, emit close-tab <i>; clamp activeTab;
     if no tabs remain emit close after it
   - tab.<i> -> activeTab=i, emit activate-tab <i>
   - splitter.<k> -> begin splitter drag, emit splitter.start <k>
   - panelheader.<name> -> emit panel.drag <name>
   - menu.<i> -> emit menu.command <i>, menu=0

move:

- move drag: dx = x-lastX, dy = y-lastY, update last, emit window.move <dx> <dy>.
  Once per drag, when y <= 6 emit snap.top; else when x <= 6 emit snap.left;
  else when x >= W-6 emit snap.right (first match wins, then latch)
- resize drag: emit resize <edge> <dx> <dy> and update last
- splitter drag: let sp be the splitter in the current layout;
  pos = (axis == h ? x - sp.rect.x : y - sp.rect.y);
  ratio = clamp(floor((1000*pos + floor(sp.avail/2)) / sp.avail), 200, 800);
  store it and emit splitter <k> <ratio>
- no drag: hit-test; if the token differs from the previous hover token (initially none)
  emit hover <token> and remember it

up: if a drag is active emit drag.end (move), resize.end or splitter.end, then clear it.

dbl: token caption or tabstrip -> toggle maximize (maximize / restore); otherwise nothing.

key: Escape with the menu open -> menu=0, emit menu.close; F11 -> toggle maximize; else ignored.

## 7. Layout timing

- H lines are computed against the **initial** layout (before any event).
- L lines are the **final** layout (after all events, using the final split ratios).
- Ops appear in event order. The S line is last.

## 8. Canonical output (byte-exact)

    BWRE/1 <language-id>
    L <id> <role> <x> <y> <w> <h>        # one per rect, layout order
    H <x> <y> <token>                    # one per scene hit, scene order
    O <op> <args...>                     # one per operation, event order
    S active=<0|1> state=<normal|maximized|minimized> tab=<i> menu=<0|1> ratios=<k>:<permille>;...|-
    END

- integers only, no leading zeros, no plus signs, a single dash for an empty ratios list
- ratios are listed in splitter emission order, e.g. ratios=1:720;2:580
- exactly one space between fields, LF line endings, trailing newline after END
- the first line is the only language-specific line (conformance ignores it)

## 9. Tiers

- full — L + H + O + S, plus optional --svg
- layout — L + H only (for languages without a practical event loop, e.g. COBOL / Verilog)

Conformance compares only the lines of the declared tier.

## 10. Native window requirements (languages with a GUI toolkit)

1. create an **undecorated** top-level window (no system caption or border)
2. paint the BWRE layout itself (GDI / Direct2D / Cairo / Canvas / AWT ...)
3. implement real window operations: drag by title bar or tab strip, resize from the eight edges,
   minimize, maximize/restore, close, double-click caption, tab activation and close,
   splitter drag with the same permille math
4. expose --self-test that prints the canonical output without opening a window

## 11. Adobe mapping (why this shape)

Photoshop and After Effects render the whole frame themselves: a 40 px dark title bar with
custom min/max/close glyphs, a document tab strip, docked panels with draggable headers and
6 px splitters, a 24 px status bar, and a 6 px invisible resize border that wins hit-testing
over every child. BWRE/1 encodes exactly those constants so a port reproduces the interaction
feel, not just the picture.
