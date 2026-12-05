# BWRE/1 — layout: scene -> ordered rect list (integer arithmetic only).
# Rects are emitted in exactly the order SPEC.md section 4 mandates, because the
# canonical output is compared line by line.

function bwre_rect(id, role, x, y, w, h) {
  NRECT++
  RID[NRECT] = id
  RROLE[NRECT] = role
  RX[NRECT] = x
  RY[NRECT] = y
  RW[NRECT] = w
  RH[NRECT] = h
  return NRECT
}

# First rect with this id (the reference uses Array.find, i.e. first match).
function bwre_find_rect(id,   i) {
  for (i = 1; i <= NRECT; i++) if (RID[i] == id) return i
  return 0
}

# Half-open rect containment: [x, x+w) x [y, y+h).
function bwre_inside(rx, ry, rw, rh, px, py) {
  return px >= rx && py >= ry && px < rx + rw && py < ry + rh
}

function bwre_layout(useRatios,   i, tw, tx, ty, cx, cy, dy, dh, label, right) {
  NRECT = 0
  NSPLIT = 0
  bwre_metrics()

  bwre_rect("frame", "frame", 0, 0, SC_W, SC_H)
  bwre_rect("titlebar", "titlebar", 0, 0, SC_W, M_TITLEH)
  bwre_rect("button.min", "button", SC_W - 3 * M_BTNW, 0, M_BTNW, M_TITLEH)
  bwre_rect("button.max", "button", SC_W - 2 * M_BTNW, 0, M_BTNW, M_TITLEH)
  bwre_rect("button.close", "button", SC_W - M_BTNW, 0, M_BTNW, M_TITLEH)
  bwre_rect("tabstrip", "tabstrip", 0, M_TITLEH, SC_W, M_TABH)

  # Tab width grows with the title (7 px per code point) but stays inside 120..220
  # and never spills past the 8 px right margin.
  tx = 8
  for (i = 1; i <= NTABS; i++) {
    label = TAB[i]
    tw = bwre_clamp(60 + 7 * length(label), 120, 220)
    right = SC_W - 8 - tx
    if (tx + tw > SC_W - 8) tw = (right > 0) ? right : 0
    ty = M_TITLEH
    bwre_rect("tab." (i - 1), "tab", tx, ty, tw, M_TABH)
    cx = tx + tw - 24
    cy = ty + bwre_floor_div(M_TABH - 16, 2)
    bwre_rect("tabclose." (i - 1), "tabclose", cx, cy, 16, 16)
    tx += tw + 2
  }

  bwre_rect("statusbar", "statusbar", 0, SC_H - M_STATUSH, SC_W, M_STATUSH)
  dy = M_TITLEH + M_TABH
  dh = SC_H - dy - M_STATUSH
  bwre_rect("docarea", "docarea", 0, dy, SC_W, dh)

  if (DK_ROOT) bwre_walk(DK_ROOT, 0, dy, SC_W, dh, useRatios)

  if (MENU_OPEN) {
    bwre_rect("menu", "menu", 8, M_TITLEH, 200, 32 * NMENU)
    for (i = 1; i <= NMENU; i++) bwre_rect("menu." (i - 1), "menuitem", 8, M_TITLEH + (i - 1) * 32, 200, 32)
  }
}

# Depth-first dock traversal. Splitter ids are handed out in emission order, which
# is why the id is reserved before the first child is walked.
function bwre_walk(node, x, y, w, h, useRatios,   horiz, avail, ratio, a, low, high, sid,
                   ax, ay, aw, ah, bx, by, bw2, bh2, sx, sy, sw2, sh2) {
  if (DK_KIND[node] == "panel") {
    bwre_rect("panel." DK_NAME[node], "panel", x, y, w, h)
    bwre_rect("panelheader." DK_NAME[node], "panelheader", x, y, w, M_PANELH)
    return
  }
  horiz = (DK_AXIS[node] == "h")
  avail = (horiz ? w : h) - M_SPLITW
  sid = NSPLIT + 1
  ratio = (useRatios && (sid in RATIO)) ? RATIO[sid] : DK_RATIO[node]
  # a = floor((avail*permille + 500) / 1000), clamped so neither child drops below
  # MIN_CHILD (or below avail when the node itself is smaller than 2*MIN_CHILD).
  low = (MIN_CHILD < avail) ? MIN_CHILD : avail
  high = avail - low
  a = bwre_clamp(bwre_floor_div(avail * ratio + 500, 1000), low, high)

  if (horiz) {
    ax = x; ay = y; aw = a; ah = h
    bx = x + a + M_SPLITW; by = y; bw2 = avail - a; bh2 = h
    sx = x + a; sy = y; sw2 = M_SPLITW; sh2 = h
  } else {
    ax = x; ay = y; aw = w; ah = a
    bx = x; by = y + a + M_SPLITW; bw2 = w; bh2 = avail - a
    sx = x; sy = y + a; sw2 = w; sh2 = M_SPLITW
  }

  NSPLIT = sid
  SPLIT_AXIS[sid] = DK_AXIS[node]
  SPLIT_RATIO[sid] = ratio
  SPLIT_AVAIL[sid] = avail
  SPLIT_NODE_X[sid] = x
  SPLIT_NODE_Y[sid] = y
  SPLIT_X[sid] = sx
  SPLIT_Y[sid] = sy
  SPLIT_W[sid] = sw2
  SPLIT_H[sid] = sh2

  bwre_walk(DK_C1[node], ax, ay, aw, ah, useRatios)
  bwre_rect("splitter." sid, "splitter", sx, sy, sw2, sh2)
  bwre_walk(DK_C2[node], bx, by, bw2, bh2, useRatios)
}
