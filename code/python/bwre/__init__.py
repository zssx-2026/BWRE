"""BWRE/1 — Built-in Window Rendering Engine, Python port.

Library API (all pure functions, no I/O):

    parse_scene(text)  -> scene dict
    parse_events(text) -> [event dict]
    layout(scene, ratios) -> {rects, splits, metrics}
    hit_test(scene, layout, x, y, ctx) -> token
    run(scene, events) -> {lines, state, ratios, ops, hits, layout}
    canonical(scene, events, lang) -> str

Every layout number is an integer: split ratios are permille integers
(0.72 -> 720) and a child extent is floor((avail*permille + 500) / 1000).
No floating point is used for layout, so all ports agree byte for byte.
"""

from __future__ import annotations

import re

SPEC = "BWRE/1"
MIN_CHILD = 120
RESIZE = 6

# ASCII whitespace only: identical tokenizer behaviour in every port.
WS = " \t\r\n\f\v"

DEFAULT_THEME = {
    "bg": "#1b1b1b",
    "chrome": "#2b2b2b",
    "border": "#0e0e0e",
    "text": "#d6d6d6",
    "accent": "#2d7ff9",
    "panel": "#232323",
    "panelHeader": "#2f2f2f",
    "tabActive": "#3a3a3a",
    "tabIdle": "#262626",
    "btnHover": "#3f3f3f",
    "radius": "8",
    "titleH": "40",
    "tabH": "32",
    "panelH": "28",
    "statusH": "24",
    "splitW": "6",
    "btnW": "46",
}


def clamp(v: int, lo: int, hi: int) -> int:
    """Same evaluation order as the reference: lo wins when lo > hi."""
    return lo if v < lo else (hi if v > hi else v)


def to_int(s) -> int:
    """Truncate-toward-zero integer parse of a leading decimal, never a float."""
    if s is None:
        return 0
    s = str(s).strip(WS)
    i, n = 0, len(s)
    sign = 1
    if i < n and s[i] in "+-":
        if s[i] == "-":
            sign = -1
        i += 1
    start = i
    while i < n and s[i] in "0123456789":
        i += 1
    digits = s[start:i]
    return sign * int(digits) if digits else 0


def permille(s) -> int:
    """Decimal string -> permille integer (0.72 -> 720) by digit slicing."""
    s = str(s).strip(WS)
    neg = False
    if s.startswith("-"):
        neg = True
        s = s[1:]
    dot = s.find(".")
    ip = s if dot < 0 else s[:dot]
    fp = "" if dot < 0 else s[dot + 1:]
    if ip == "":
        ip = "0"
    fp = (fp + "000")[:3]
    v = to_int(ip) * 1000 + to_int(fp)
    return -v if neg else v


def tokenize(line: str) -> list[str]:
    """Whitespace split with double quotes and backslash escapes."""
    out = []
    i, n = 0, len(line)
    while i < n:
        while i < n and line[i] in WS:
            i += 1
        if i >= n:
            break
        if line[i] == '"':
            i += 1
            buf = []
            while i < n and line[i] != '"':
                if line[i] == "\\" and i + 1 < n:
                    i += 1
                buf.append(line[i])
                i += 1
            i += 1
            out.append("".join(buf))
        else:
            start = i
            while i < n and line[i] not in WS:
                i += 1
            out.append(line[start:i])
    return out


def _at(t: list[str], i: int) -> str:
    return t[i] if i < len(t) else ""


def parse_scene(text: str) -> dict:
    sc = {
        "id": "scene",
        "w": 800,
        "h": 600,
        "dpi": 1,
        "state": "normal",
        "active": 1,
        "title": "BWRE",
        "theme": dict(DEFAULT_THEME),
        "dock": None,
        "tabs": [],
        "active_tab": 0,
        "menu": {"open": 0, "items": []},
        "hits": [],
    }
    stack: list = []
    for raw in re.split(r"\r?\n", text):
        line = raw.strip(WS)
        if not line or line.startswith("#"):
            continue
        t = tokenize(line)
        k = t[0]
        if k == "scene":
            sc["id"] = _at(t, 1)
            sc["w"] = to_int(_at(t, 2))
            sc["h"] = to_int(_at(t, 3))
            sc["dpi"] = to_int(_at(t, 4))
            sc["state"] = _at(t, 5)
            sc["active"] = to_int(_at(t, 6))
            sc["title"] = t[7] if len(t) > 7 else "BWRE"
        elif k == "theme":
            for kv in t[1:]:
                p = kv.find("=")
                if p > 0:
                    sc["theme"][kv[:p]] = kv[p + 1:]
        elif k == "dock":
            depth = to_int(_at(t, 1))
            if _at(t, 2) == "panel":
                node = {"kind": "panel", "name": _at(t, 3)}
            else:
                node = {"kind": "split", "axis": _at(t, 2),
                        "ratio": permille(_at(t, 3)), "children": []}
            while len(stack) > depth:
                stack.pop()
            if depth == 0:
                sc["dock"] = node
            else:
                parent = stack[depth - 1] if depth - 1 < len(stack) else None
                if parent is None or parent["kind"] != "split":
                    raise ValueError("dock: bad parent depth %d" % depth)
                parent["children"].append(node)
            while len(stack) < depth:
                stack.append(None)
            stack.append(node)
        elif k == "tabs":
            sc["tabs"] = t[2:]
        elif k == "active":
            sc["active_tab"] = to_int(_at(t, 1))
        elif k == "menu":
            sc["menu"]["open"] = to_int(_at(t, 1))
            sc["menu"]["items"] = t[3:]
        elif k == "hits":
            sc["hits"] = []
        elif k == "hit":
            sc["hits"].append((to_int(_at(t, 1)), to_int(_at(t, 2))))
    return sc


def parse_events(text: str) -> list[dict]:
    ev = []
    for raw in re.split(r"\r?\n", text):
        line = raw.strip(WS)
        if not line or line.startswith("#"):
            continue
        t = tokenize(line)
        ev.append({"type": t[0], "a": _at(t, 1), "b": _at(t, 2), "c": _at(t, 3)})
    return ev


def metrics(sc: dict) -> dict:
    th = sc["theme"]
    return {
        "titleH": to_int(th["titleH"]),
        "tabH": to_int(th["tabH"]),
        "panelH": to_int(th["panelH"]),
        "statusH": to_int(th["statusH"]),
        "splitW": to_int(th["splitW"]),
        "btnW": to_int(th["btnW"]),
        "radius": to_int(th["radius"]),
    }


def layout(sc: dict, ratios: dict | None = None) -> dict:
    """Emit rects in the normative order; ratios overrides split ratios by id."""
    W, H = sc["w"], sc["h"]
    m = metrics(sc)
    rects: list[dict] = []
    splits: list[dict] = []

    def push(rid, role, x, y, w, h):
        rects.append({"id": rid, "role": role, "x": x, "y": y, "w": w, "h": h})

    push("frame", "frame", 0, 0, W, H)
    push("titlebar", "titlebar", 0, 0, W, m["titleH"])
    bw = m["btnW"]
    push("button.min", "button", W - 3 * bw, 0, bw, m["titleH"])
    push("button.max", "button", W - 2 * bw, 0, bw, m["titleH"])
    push("button.close", "button", W - bw, 0, bw, m["titleH"])
    push("tabstrip", "tabstrip", 0, m["titleH"], W, m["tabH"])

    tx = 8
    for i, label in enumerate(sc["tabs"]):
        tw = clamp(60 + 7 * len(label), 120, 220)
        if tx + tw > W - 8:
            tw = max(0, W - 8 - tx)
        ty = m["titleH"]
        push("tab." + str(i), "tab", tx, ty, tw, m["tabH"])
        push("tabclose." + str(i), "tabclose", tx + tw - 24,
             ty + (m["tabH"] - 16) // 2, 16, 16)
        tx += tw + 2

    push("statusbar", "statusbar", 0, H - m["statusH"], W, m["statusH"])
    dy = m["titleH"] + m["tabH"]
    dh = H - dy - m["statusH"]
    push("docarea", "docarea", 0, dy, W, dh)

    def walk(node, rect):
        if node["kind"] == "panel":
            push("panel." + node["name"], "panel", rect["x"], rect["y"], rect["w"], rect["h"])
            push("panelheader." + node["name"], "panelheader", rect["x"], rect["y"],
                 rect["w"], m["panelH"])
            return
        horiz = node["axis"] == "h"
        avail = (rect["w"] if horiz else rect["h"]) - m["splitW"]
        sid = str(len(splits) + 1)
        ratio = ratios[sid] if (ratios is not None and sid in ratios) else node["ratio"]
        a = (avail * ratio + 500) // 1000
        lim = min(MIN_CHILD, avail)
        a = clamp(a, lim, avail - lim)
        if horiz:
            arect = {"x": rect["x"], "y": rect["y"], "w": a, "h": rect["h"]}
            srect = {"x": rect["x"] + a, "y": rect["y"], "w": m["splitW"], "h": rect["h"]}
            brect = {"x": rect["x"] + a + m["splitW"], "y": rect["y"],
                     "w": avail - a, "h": rect["h"]}
        else:
            arect = {"x": rect["x"], "y": rect["y"], "w": rect["w"], "h": a}
            srect = {"x": rect["x"], "y": rect["y"] + a, "w": rect["w"], "h": m["splitW"]}
            brect = {"x": rect["x"], "y": rect["y"] + a + m["splitW"],
                     "w": rect["w"], "h": avail - a}
        # splitter ids follow emission order, so register the split before
        # descending: nested splits then get later ids.
        splits.append({"id": sid, "axis": node["axis"], "ratio": ratio,
                       "rect": rect, "sRect": srect, "avail": avail})
        walk(node["children"][0], arect)
        push("splitter." + sid, "splitter", srect["x"], srect["y"], srect["w"], srect["h"])
        walk(node["children"][1], brect)

    if sc["dock"] is not None:
        walk(sc["dock"], {"x": 0, "y": dy, "w": W, "h": dh})

    if sc["menu"]["open"]:
        mh, mw = 32, 200
        push("menu", "menu", 8, m["titleH"], mw, mh * len(sc["menu"]["items"]))
        for i in range(len(sc["menu"]["items"])):
            push("menu." + str(i), "menuitem", 8, m["titleH"] + i * mh, mw, mh)

    return {"rects": rects, "splits": splits, "metrics": m}


def _inside(r: dict, x: int, y: int) -> bool:
    return r["x"] <= x < r["x"] + r["w"] and r["y"] <= y < r["y"] + r["h"]


def hit_test(sc: dict, L: dict, x: int, y: int, ctx: dict | None = None) -> str:
    """Normative priority: menu, resize border, buttons, tabs, splitters, headers..."""
    state = ctx["state"] if ctx and ctx.get("state") else sc["state"]
    menu_open = ctx["menu"] if ctx and ctx.get("menu") is not None else sc["menu"]["open"]
    by_id = {r["id"]: r for r in L["rects"]}

    if menu_open:
        menu = by_id.get("menu")
        if menu is not None and _inside(menu, x, y):
            for i in range(len(sc["menu"]["items"])):
                it = by_id.get("menu." + str(i))
                if it is not None and _inside(it, x, y):
                    return "menu." + str(i)
            return "menu"

    if state == "normal" and 0 <= x < sc["w"] and 0 <= y < sc["h"]:
        e = RESIZE
        left, right = x < e, x >= sc["w"] - e
        top, bottom = y < e, y >= sc["h"] - e
        if top and left:
            return "resize.nw"
        if top and right:
            return "resize.ne"
        if bottom and left:
            return "resize.sw"
        if bottom and right:
            return "resize.se"
        if top:
            return "resize.n"
        if bottom:
            return "resize.s"
        if left:
            return "resize.w"
        if right:
            return "resize.e"

    for rid in ("button.close", "button.max", "button.min"):
        r = by_id.get(rid)
        if r is not None and _inside(r, x, y):
            return rid

    for i in range(len(sc["tabs"])):
        c = by_id.get("tabclose." + str(i))
        if c is not None and _inside(c, x, y):
            return "tabclose." + str(i)
        t = by_id.get("tab." + str(i))
        if t is not None and _inside(t, x, y):
            return "tab." + str(i)

    for s in L["splits"]:
        if _inside(s["sRect"], x, y):
            return "splitter." + s["id"]

    for r in L["rects"]:
        if r["role"] == "panelheader" and _inside(r, x, y):
            return "panelheader." + r["id"][12:]

    ts = by_id.get("tabstrip")
    if ts is not None and _inside(ts, x, y):
        return "tabstrip"
    tb = by_id.get("titlebar")
    if tb is not None and _inside(tb, x, y):
        return "caption"
    sb = by_id.get("statusbar")
    if sb is not None and _inside(sb, x, y):
        return "statusbar"
    if 0 <= x < sc["w"] and 0 <= y < sc["h"]:
        return "client"
    return "outside"


def run(sc: dict, events: list[dict]) -> dict:
    """Drive the interaction state machine; L lines use the final layout."""
    L0 = layout(sc)
    hits = [{"x": h[0], "y": h[1],
             "token": hit_test(sc, L0, h[0], h[1],
                               {"state": sc["state"], "menu": sc["menu"]["open"]})}
            for h in sc["hits"]]

    st = {"active": sc["active"], "state": sc["state"],
          "activeTab": sc["active_tab"], "menu": sc["menu"]["open"]}
    ratios = {s["id"]: s["ratio"] for s in L0["splits"]}
    ops: list[str] = []
    drag = None
    hover = None
    W = sc["w"]

    for e in events:
        x, y = to_int(e["a"]), to_int(e["b"])
        typ = e["type"]
        if typ == "down":
            tok = hit_test(sc, layout(sc, ratios), x, y,
                           {"state": st["state"], "menu": st["menu"]})
            if not st["active"]:
                st["active"] = 1
                ops.append("activate")
            if st["menu"] and not tok.startswith("menu"):
                st["menu"] = 0
                ops.append("menu.close")
                tok = hit_test(sc, layout(sc, ratios), x, y,
                               {"state": st["state"], "menu": st["menu"]})
            if tok == "caption" or tok == "tabstrip":
                drag = {"mode": "move", "lastX": x, "lastY": y, "snapped": False}
                ops.append("drag.start move")
            elif tok.startswith("resize."):
                drag = {"mode": "resize", "edge": tok[7:], "lastX": x, "lastY": y}
                ops.append("resize.start " + drag["edge"])
            elif tok == "button.min":
                st["state"] = "minimized"
                ops.append("minimize")
            elif tok == "button.max":
                if st["state"] == "maximized":
                    st["state"] = "normal"
                    ops.append("restore")
                else:
                    st["state"] = "maximized"
                    ops.append("maximize")
            elif tok == "button.close":
                ops.append("close")
            elif tok.startswith("tabclose."):
                i = to_int(tok[9:])
                ops.append("close-tab " + str(i))
                sc = dict(sc, tabs=[t for k, t in enumerate(sc["tabs"]) if k != i])
                st["activeTab"] = clamp(st["activeTab"], 0, max(0, len(sc["tabs"]) - 1))
                if not sc["tabs"]:
                    ops.append("close")
            elif tok.startswith("tab."):
                st["activeTab"] = to_int(tok[4:])
                ops.append("activate-tab " + str(st["activeTab"]))
            elif tok.startswith("splitter."):
                sid = tok[9:]
                drag = {"mode": "splitter", "sid": sid, "lastX": x, "lastY": y}
                ops.append("splitter.start " + sid)
            elif tok.startswith("panelheader."):
                ops.append("panel.drag " + tok[12:])
            elif tok.startswith("menu."):
                ops.append("menu.command " + tok[5:])
                st["menu"] = 0
        elif typ == "move":
            if drag and drag["mode"] == "move":
                dx, dy = x - drag["lastX"], y - drag["lastY"]
                drag["lastX"], drag["lastY"] = x, y
                ops.append("window.move %d %d" % (dx, dy))
                # snap latch: only the first qualifying edge fires per drag
                if not drag["snapped"]:
                    if y <= 6:
                        ops.append("snap.top")
                        drag["snapped"] = True
                    elif x <= 6:
                        ops.append("snap.left")
                        drag["snapped"] = True
                    elif x >= W - 6:
                        ops.append("snap.right")
                        drag["snapped"] = True
            elif drag and drag["mode"] == "resize":
                dx, dy = x - drag["lastX"], y - drag["lastY"]
                drag["lastX"], drag["lastY"] = x, y
                ops.append("resize %s %d %d" % (drag["edge"], dx, dy))
            elif drag and drag["mode"] == "splitter":
                Lc = layout(sc, ratios)
                sp = next((s for s in Lc["splits"] if s["id"] == drag["sid"]), None)
                if sp is not None and sp["avail"] > 0:
                    pos = x - sp["rect"]["x"] if sp["axis"] == "h" else y - sp["rect"]["y"]
                    ratio = clamp((1000 * pos + sp["avail"] // 2) // sp["avail"], 200, 800)
                    ratios[drag["sid"]] = ratio
                    ops.append("splitter %s %d" % (drag["sid"], ratio))
            else:
                tok = hit_test(sc, layout(sc, ratios), x, y,
                               {"state": st["state"], "menu": st["menu"]})
                if tok != hover:
                    hover = tok
                    ops.append("hover " + tok)
        elif typ == "up":
            if drag:
                ops.append(("drag" if drag["mode"] == "move" else drag["mode"]) + ".end")
                drag = None
        elif typ == "dbl":
            tok = hit_test(sc, layout(sc, ratios), x, y,
                           {"state": st["state"], "menu": st["menu"]})
            if tok == "caption" or tok == "tabstrip":
                if st["state"] == "maximized":
                    st["state"] = "normal"
                    ops.append("restore")
                else:
                    st["state"] = "maximized"
                    ops.append("maximize")
        elif typ == "key":
            if e["a"] == "Escape" and st["menu"]:
                st["menu"] = 0
                ops.append("menu.close")
            elif e["a"] == "F11":
                if st["state"] == "maximized":
                    st["state"] = "normal"
                    ops.append("restore")
                else:
                    st["state"] = "maximized"
                    ops.append("maximize")

    L = layout(sc, ratios)
    lines = []
    for r in L["rects"]:
        lines.append(" ".join(["L", r["id"], r["role"], str(r["x"]), str(r["y"]),
                               str(r["w"]), str(r["h"])]))
    for h in hits:
        lines.append(" ".join(["H", str(h["x"]), str(h["y"]), h["token"]]))
    for o in ops:
        lines.append("O " + o)
    rat = ";".join(s["id"] + ":" + str(ratios[s["id"]]) for s in L["splits"]) or "-"
    lines.append("S active=%d state=%s tab=%d menu=%d ratios=%s"
                 % (1 if st["active"] else 0, st["state"], st["activeTab"],
                    st["menu"], rat))
    return {"lines": lines, "state": st, "ratios": ratios, "ops": ops,
            "hits": hits, "layout": L}


def canonical(sc: dict, events: list[dict], lang: str = "python") -> str:
    res = run(sc, events)
    return "\n".join([SPEC + " " + lang] + res["lines"] + ["END"]) + "\n"
