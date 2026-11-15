"""Thin command line front end for the BWRE/1 Python port."""

from __future__ import annotations

import sys

from . import SPEC, canonical, parse_events, parse_scene

# --self-test runs this embedded scene/event pair so the CLI can be checked
# without touching the filesystem and without opening a window (spec 10.4).
SELFTEST_SCENE = """\
scene selftest 640 420 1.0 normal 1 "BWRE - selftest"
theme titleH=32 tabH=28 panelH=24 statusH=20 splitW=4 btnW=38
dock 0 v 0.7
dock 1 panel canvas
dock 1 panel console
tabs 2 "a.bwre" "b.bwre"
active 0
menu 0 0
hits 3
hit 2 2
hit 320 16
hit 320 300
"""

SELFTEST_EVENTS = """\
down 320 300
move 320 290
up 320 290
dbl 320 16
"""


def read_text(path: str) -> str:
    with open(path, "r", encoding="utf-8", newline="") as fh:
        return fh.read()


def main(argv: list[str]) -> int:
    scene_path = None
    events_path = None
    lang = "python"
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--scene" and i + 1 < len(argv):
            scene_path = argv[i + 1]
            i += 2
        elif a == "--events" and i + 1 < len(argv):
            events_path = argv[i + 1]
            i += 2
        elif a == "--lang" and i + 1 < len(argv):
            lang = argv[i + 1]
            i += 2
        elif a == "--self-test":
            out = canonical(parse_scene(SELFTEST_SCENE), parse_events(SELFTEST_EVENTS), lang)
            sys.stdout.buffer.write(out.encode("utf-8"))
            sys.stdout.buffer.flush()
            return 0
        else:
            i += 1

    if not scene_path:
        sys.stderr.write("usage: bwre --scene <path.scene> [--events <path.events>] "
                         "[--lang <id>] | --self-test\n")
        return 2

    sc = parse_scene(read_text(scene_path))
    ev = parse_events(read_text(events_path)) if events_path else []
    out = canonical(sc, ev, lang)
    sys.stdout.buffer.write(out.encode("utf-8"))
    sys.stdout.buffer.flush()
    return 0
