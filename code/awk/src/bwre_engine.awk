# BWRE/1 — interaction state machine: events -> ops, plus the canonical writer.
# Layout is recomputed on demand (the scene is tiny) so hit-testing always sees the
# ratios and tab set that are current at that moment.

function bwre_op(s) {
  OP[++OP_N] = s
}

function bwre_toggle_maximize() {
  if (ST_STATE == "maximized") { ST_STATE = "normal"; bwre_op("restore") }
  else { ST_STATE = "maximized"; bwre_op("maximize") }
}

# run(scene, events) — fills HITTOK/OP and leaves the final layout in RECT/SPLIT.
function bwre_run(   i, x, y, tok, sid, pos, ratio, dx, dy, hover, tabidx, last) {
  OP_N = 0

  bwre_layout(0)
  # H lines are taken against the initial layout and the initial state (SPEC 7).
  for (i = 1; i <= NHITS; i++) HITTOK[i] = bwre_hit(HITX[i], HITY[i], SC_STATE, MENU_OPEN)

  ST_ACTIVE = SC_ACTIVE
  ST_STATE = SC_STATE
  ST_TAB = SC_ACTIVETAB
  ST_MENU = MENU_OPEN
  for (i = 1; i <= NSPLIT; i++) RATIO[i] = SPLIT_RATIO[i]

  DRAG_MODE = ""
  DRAG_SNAPPED = 0
  hover = ""

  for (i = 1; i <= NEVT; i++) {
    x = EVT_A[i] + 0
    y = EVT_B[i] + 0

    if (EVT_TYPE[i] == "down") {
      bwre_layout(1)
      tok = bwre_hit(x, y, ST_STATE, ST_MENU)
      if (!ST_ACTIVE) { ST_ACTIVE = 1; bwre_op("activate") }
      # A click outside the open menu closes it first, then the click is re-routed
      # against the layout without the overlay.
      if (ST_MENU && substr(tok, 1, 4) != "menu") {
        ST_MENU = 0
        bwre_op("menu.close")
        bwre_layout(1)
        tok = bwre_hit(x, y, ST_STATE, ST_MENU)
      }
      if (tok == "caption" || tok == "tabstrip") {
        DRAG_MODE = "move"; DRAG_LASTX = x; DRAG_LASTY = y; DRAG_SNAPPED = 0
        bwre_op("drag.start move")
      } else if (substr(tok, 1, 7) == "resize.") {
        DRAG_MODE = "resize"; DRAG_EDGE = substr(tok, 8); DRAG_LASTX = x; DRAG_LASTY = y
        bwre_op("resize.start " DRAG_EDGE)
      } else if (tok == "button.min") {
        ST_STATE = "minimized"; bwre_op("minimize")
      } else if (tok == "button.max") {
        bwre_toggle_maximize()
      } else if (tok == "button.close") {
        bwre_op("close")
      } else if (substr(tok, 1, 9) == "tabclose.") {
        tabidx = substr(tok, 10) + 0
        bwre_op("close-tab " tabidx)
        bwre_remove_tab(tabidx + 1)
        last = (NTABS - 1 > 0) ? NTABS - 1 : 0
        ST_TAB = bwre_clamp(ST_TAB, 0, last)
        if (NTABS == 0) bwre_op("close")
      } else if (substr(tok, 1, 4) == "tab.") {
        ST_TAB = substr(tok, 5) + 0
        bwre_op("activate-tab " ST_TAB)
      } else if (substr(tok, 1, 9) == "splitter.") {
        DRAG_SID = substr(tok, 10) + 0
        DRAG_MODE = "splitter"; DRAG_LASTX = x; DRAG_LASTY = y
        bwre_op("splitter.start " DRAG_SID)
      } else if (substr(tok, 1, 12) == "panelheader.") {
        bwre_op("panel.drag " substr(tok, 13))
      } else if (substr(tok, 1, 5) == "menu.") {
        bwre_op("menu.command " substr(tok, 6))
        ST_MENU = 0
      }
    } else if (EVT_TYPE[i] == "move") {
      if (DRAG_MODE == "move") {
        dx = x - DRAG_LASTX; dy = y - DRAG_LASTY
        DRAG_LASTX = x; DRAG_LASTY = y
        bwre_op("window.move " dx " " dy)
        # Snap latch: the first edge touched during a drag wins, once per drag.
        if (!DRAG_SNAPPED) {
          if (y <= 6) { bwre_op("snap.top"); DRAG_SNAPPED = 1 }
          else if (x <= 6) { bwre_op("snap.left"); DRAG_SNAPPED = 1 }
          else if (x >= SC_W - 6) { bwre_op("snap.right"); DRAG_SNAPPED = 1 }
        }
      } else if (DRAG_MODE == "resize") {
        dx = x - DRAG_LASTX; dy = y - DRAG_LASTY
        DRAG_LASTX = x; DRAG_LASTY = y
        bwre_op("resize " DRAG_EDGE " " dx " " dy)
      } else if (DRAG_MODE == "splitter") {
        bwre_layout(1)
        sid = DRAG_SID
        if (sid >= 1 && sid <= NSPLIT && SPLIT_AVAIL[sid] > 0) {
          pos = (SPLIT_AXIS[sid] == "h") ? x - SPLIT_NODE_X[sid] : y - SPLIT_NODE_Y[sid]
          ratio = bwre_clamp(bwre_floor_div(1000 * pos + bwre_floor_div(SPLIT_AVAIL[sid], 2), SPLIT_AVAIL[sid]), 200, 800)
          RATIO[sid] = ratio
          bwre_op("splitter " sid " " ratio)
        }
      } else {
        bwre_layout(1)
        tok = bwre_hit(x, y, ST_STATE, ST_MENU)
        if (tok != hover) { hover = tok; bwre_op("hover " tok) }
      }
    } else if (EVT_TYPE[i] == "up") {
      if (DRAG_MODE != "") {
        bwre_op((DRAG_MODE == "move" ? "drag" : DRAG_MODE) ".end")
        DRAG_MODE = ""
      }
    } else if (EVT_TYPE[i] == "dbl") {
      bwre_layout(1)
      tok = bwre_hit(x, y, ST_STATE, ST_MENU)
      if (tok == "caption" || tok == "tabstrip") bwre_toggle_maximize()
    } else if (EVT_TYPE[i] == "key") {
      if (EVT_A[i] == "Escape" && ST_MENU) { ST_MENU = 0; bwre_op("menu.close") }
      else if (EVT_A[i] == "F11") bwre_toggle_maximize()
    }
  }

  bwre_layout(1)
}

# canonical(): BWRE/1 header, L lines, H lines, O lines, S line, END.
function bwre_emit(lang,   i, rat) {
  printf "BWRE/1 %s\n", lang
  for (i = 1; i <= NRECT; i++)
    printf "L %s %s %d %d %d %d\n", RID[i], RROLE[i], RX[i], RY[i], RW[i], RH[i]
  for (i = 1; i <= NHITS; i++)
    printf "H %d %d %s\n", HITX[i], HITY[i], HITTOK[i]
  for (i = 1; i <= OP_N; i++) printf "O %s\n", OP[i]
  rat = ""
  for (i = 1; i <= NSPLIT; i++) rat = rat (i > 1 ? ";" : "") i ":" RATIO[i]
  if (rat == "") rat = "-"
  printf "S active=%d state=%s tab=%d menu=%d ratios=%s\n", (ST_ACTIVE ? 1 : 0), ST_STATE, ST_TAB, ST_MENU, rat
  printf "END\n"
}
