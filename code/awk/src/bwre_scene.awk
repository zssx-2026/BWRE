# BWRE/1 — scene model and .scene / .events parsers.
# The dock tree is stored in flat arrays (awk has no records): every node has a
# kind, an axis+ratio (splits) or a name (panels), and at most two children.

function bwre_theme_defaults() {
  THEME["bg"] = "#1b1b1b"
  THEME["chrome"] = "#2b2b2b"
  THEME["border"] = "#0e0e0e"
  THEME["text"] = "#d6d6d6"
  THEME["accent"] = "#2d7ff9"
  THEME["panel"] = "#232323"
  THEME["panelHeader"] = "#2f2f2f"
  THEME["tabActive"] = "#3a3a3a"
  THEME["tabIdle"] = "#262626"
  THEME["btnHover"] = "#3f3f3f"
  THEME["radius"] = "8"
  THEME["titleH"] = "40"
  THEME["tabH"] = "32"
  THEME["panelH"] = "28"
  THEME["statusH"] = "24"
  THEME["splitW"] = "6"
  THEME["btnW"] = "46"
}

# Numeric theme tokens, resolved once per layout call.
function bwre_metrics() {
  M_TITLEH = THEME["titleH"] + 0
  M_TABH = THEME["tabH"] + 0
  M_PANELH = THEME["panelH"] + 0
  M_STATUSH = THEME["statusH"] + 0
  M_SPLITW = THEME["splitW"] + 0
  M_BTNW = THEME["btnW"] + 0
  M_RADIUS = THEME["radius"] + 0
}

function bwre_new_node(kind,   n) {
  n = ++NDOCK
  DK_KIND[n] = kind
  DK_NAME[n] = ""
  DK_AXIS[n] = ""
  DK_RATIO[n] = 0
  DK_C1[n] = 0
  DK_C2[n] = 0
  DK_NC[n] = 0
  return n
}

# parseScene(): header, theme overrides, dock tree, tabs, menu and hit points.
function bwre_parse_scene(path,   i, j, k, t, depth, node, parent, kv, p, n, line) {
  SC_ID = "scene"
  SC_W = 800
  SC_H = 600
  SC_DPI = 1
  SC_STATE = "normal"
  SC_ACTIVE = 1
  SC_TITLE = "BWRE"
  NTABS = 0
  SC_ACTIVETAB = 0
  MENU_OPEN = 0
  NMENU = 0
  NHITS = 0
  NDOCK = 0
  DK_ROOT = 0
  DSTK_SP = 0
  bwre_theme_defaults()
  n = bwre_read_lines(path)
  if (n < 0) { ERR = "cannot read scene: " path; return 0 }
  for (i = 1; i <= n; i++) {
    line = bwre_trim(LINE_BUF[i])
    if (line == "" || substr(line, 1, 1) == "#") continue
    bwre_tokenize(line)
    k = TOK[1]
    if (k == "scene") {
      SC_ID = TOK[2]
      SC_W = TOK[3] + 0
      SC_H = TOK[4] + 0
      SC_DPI = TOK[5] + 0
      SC_STATE = TOK[6]
      SC_ACTIVE = TOK[7] + 0
      SC_TITLE = (TOK_N >= 8) ? TOK[8] : "BWRE"
    } else if (k == "theme") {
      for (j = 2; j <= TOK_N; j++) {
        kv = TOK[j]
        p = index(kv, "=")
        if (p > 1) THEME[substr(kv, 1, p - 1)] = substr(kv, p + 1)
      }
    } else if (k == "dock") {
      depth = TOK[2] + 0
      if (TOK[3] == "panel") {
        node = bwre_new_node("panel")
        DK_NAME[node] = TOK[4]
      } else {
        node = bwre_new_node("split")
        DK_AXIS[node] = TOK[3]
        DK_RATIO[node] = bwre_permille(TOK[4])
      }
      while (DSTK_SP > depth) DSTK_SP--
      if (depth == 0) DK_ROOT = node
      else {
        parent = DSTK[depth - 1]
        if (parent == 0 || DK_KIND[parent] != "split") { ERR = "dock: bad parent depth " depth; return 0 }
        if (DK_NC[parent] == 0) DK_C1[parent] = node
        else DK_C2[parent] = node
        DK_NC[parent]++
      }
      DSTK[depth] = node
      DSTK_SP = depth + 1
    } else if (k == "tabs") {
      NTABS = 0
      for (j = 3; j <= TOK_N; j++) TAB[++NTABS] = TOK[j]
    } else if (k == "active") {
      SC_ACTIVETAB = TOK[2] + 0
    } else if (k == "menu") {
      MENU_OPEN = TOK[2] + 0
      NMENU = 0
      for (j = 4; j <= TOK_N; j++) MENUITEM[++NMENU] = TOK[j]
    } else if (k == "hits") {
      NHITS = 0
    } else if (k == "hit") {
      HITX[++NHITS] = TOK[2] + 0
      HITY[NHITS] = TOK[3] + 0
    }
  }
  return 1
}

# parseEvents(): one event per line, extra tokens are ignored like the reference.
function bwre_parse_events(path,   i, n, line) {
  NEVT = 0
  n = bwre_read_lines(path)
  if (n < 0) { ERR = "cannot read events: " path; return 0 }
  for (i = 1; i <= n; i++) {
    line = bwre_trim(LINE_BUF[i])
    if (line == "" || substr(line, 1, 1) == "#") continue
    bwre_tokenize(line)
    NEVT++
    EVT_TYPE[NEVT] = TOK[1]
    EVT_A[NEVT] = (TOK_N >= 2) ? TOK[2] : ""
    EVT_B[NEVT] = (TOK_N >= 3) ? TOK[3] : ""
    EVT_C[NEVT] = (TOK_N >= 4) ? TOK[4] : ""
  }
  return 1
}

# Remove tab idx (1-based) and shift the tail down, matching sc.tabs.filter().
function bwre_remove_tab(idx,   i) {
  for (i = idx; i < NTABS; i++) TAB[i] = TAB[i + 1]
  delete TAB[NTABS]
  NTABS--
}
