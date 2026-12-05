# BWRE/1 — hit-test: point -> token, in the normative priority order of SPEC.md 5.
# The 6 px resize border wins over every child rect, exactly like Photoshop.

function bwre_hit(x, y, state, menuOpen,   i, r, e, l, rr, t, b, id) {
  if (menuOpen) {
    r = bwre_find_rect("menu")
    if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) {
      for (i = 1; i <= NMENU; i++) {
        r = bwre_find_rect("menu." (i - 1))
        if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "menu." (i - 1)
      }
      return "menu"
    }
  }

  if (state == "normal") {
    e = RESIZE_PX
    if (x >= 0 && x < SC_W && y >= 0 && y < SC_H) {
      l = (x < e)
      rr = (x >= SC_W - e)
      t = (y < e)
      b = (y >= SC_H - e)
      if (t && l) return "resize.nw"
      if (t && rr) return "resize.ne"
      if (b && l) return "resize.sw"
      if (b && rr) return "resize.se"
      if (t) return "resize.n"
      if (b) return "resize.s"
      if (l) return "resize.w"
      if (rr) return "resize.e"
    }
  }

  r = bwre_find_rect("button.close")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "button.close"
  r = bwre_find_rect("button.max")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "button.max"
  r = bwre_find_rect("button.min")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "button.min"

  for (i = 1; i <= NTABS; i++) {
    r = bwre_find_rect("tabclose." (i - 1))
    if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "tabclose." (i - 1)
    r = bwre_find_rect("tab." (i - 1))
    if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "tab." (i - 1)
  }

  for (i = 1; i <= NSPLIT; i++)
    if (bwre_inside(SPLIT_X[i], SPLIT_Y[i], SPLIT_W[i], SPLIT_H[i], x, y)) return "splitter." i

  for (i = 1; i <= NRECT; i++)
    if (RROLE[i] == "panelheader" && bwre_inside(RX[i], RY[i], RW[i], RH[i], x, y)) return RID[i]

  r = bwre_find_rect("tabstrip")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "tabstrip"
  r = bwre_find_rect("titlebar")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "caption"
  r = bwre_find_rect("statusbar")
  if (r && bwre_inside(RX[r], RY[r], RW[r], RH[r], x, y)) return "statusbar"

  if (x >= 0 && y >= 0 && x < SC_W && y < SC_H) return "client"
  return "outside"
}
