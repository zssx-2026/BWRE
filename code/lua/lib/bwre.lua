-- BWRE/1 — Built-in Window Rendering Engine, Lua 5.4 port.
--
-- Library API (pure functions, no I/O):
--   bwre.parse_scene(text)            -> scene table
--   bwre.parse_events(text)           -> list of event tables
--   bwre.layout(scene, ratios)        -> { rects, splits, metrics }
--   bwre.hit_test(scene, L, x, y, ctx)-> token string
--   bwre.run(scene, events)           -> { lines, state, ratios, ops, hits, layout }
--   bwre.canonical(scene, events, id) -> the exact text the conformance runner diffs
--
-- Every layout number is an integer: split ratios are permille integers
-- (0.72 -> 720) and a child extent is floor((avail * permille + 500) / 1000).
-- Lua 5.4 integers plus // (floor division) give the same result as the
-- reference implementation, so all ports agree byte for byte.

local M = {}

M.SPEC = "BWRE/1"
M.MIN_CHILD = 120
M.RESIZE = 6

-- ASCII whitespace only. Spelled with hex escapes because the set must not
-- depend on the language's escape vocabulary (\v is not portable).
local WS = " \t\r\n\x0c\x0b"

local WS_SET = {}
for i = 1, #WS do WS_SET[WS:sub(i, i)] = true end

local DEFAULT_THEME = {
  bg = "#1b1b1b",
  chrome = "#2b2b2b",
  border = "#0e0e0e",
  text = "#d6d6d6",
  accent = "#2d7ff9",
  panel = "#232323",
  panelHeader = "#2f2f2f",
  tabActive = "#3a3a3a",
  tabIdle = "#262626",
  btnHover = "#3f3f3f",
  radius = "8",
  titleH = "40",
  tabH = "32",
  panelH = "28",
  statusH = "24",
  splitW = "6",
  btnW = "46",
}

local function trim(s)
  local i, j = 1, #s
  while i <= j and WS_SET[s:sub(i, i)] do i = i + 1 end
  while j >= i and WS_SET[s:sub(j, j)] do j = j - 1 end
  return s:sub(i, j)
end

M.trim = trim

-- Same evaluation order as the reference: lo wins when lo > hi.
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

M.clamp = clamp

-- Truncate-toward-zero integer parse of a leading decimal, never a float.
function M.to_int(s)
  if s == nil then return 0 end
  s = trim(tostring(s))
  local n = #s
  local i = 1
  local sign = 1
  local c = s:sub(i, i)
  if c == "+" or c == "-" then
    if c == "-" then sign = -1 end
    i = i + 1
  end
  local start = i
  while i <= n do
    local b = s:byte(i)
    if not b or b < 48 or b > 57 then break end
    i = i + 1
  end
  if i == start then return 0 end
  return sign * math.tointeger(tonumber(s:sub(start, i - 1)))
end

-- Decimal string -> permille integer (0.72 -> 720) by digit slicing.
function M.permille(s)
  s = trim(tostring(s or ""))
  local neg = false
  if s:sub(1, 1) == "-" then
    neg = true
    s = s:sub(2)
  end
  local dot = s:find(".", 1, true)
  local ip, fp
  if dot then
    ip = s:sub(1, dot - 1)
    fp = s:sub(dot + 1)
  else
    ip = s
    fp = ""
  end
  if ip == "" then ip = "0" end
  fp = (fp .. "000"):sub(1, 3)
  local v = M.to_int(ip) * 1000 + M.to_int(fp)
  if neg then return -v end
  return v
end

-- Whitespace split honouring double quotes and backslash escapes.
local function tokenize(line)
  local out = {}
  local i, n = 1, #line
  while i <= n do
    while i <= n and WS_SET[line:sub(i, i)] do i = i + 1 end
    if i > n then break end
    if line:sub(i, i) == '"' then
      i = i + 1
      local buf = {}
      while i <= n and line:sub(i, i) ~= '"' do
        if line:sub(i, i) == "\\" and i + 1 <= n then i = i + 1 end
        buf[#buf + 1] = line:sub(i, i)
        i = i + 1
      end
      i = i + 1
      out[#out + 1] = table.concat(buf)
    else
      local start = i
      while i <= n and not WS_SET[line:sub(i, i)] do i = i + 1 end
      out[#out + 1] = line:sub(start, i - 1)
    end
  end
  return out
end

M.tokenize = tokenize

local function at(t, i)
  local v = t[i]
  if v == nil then return "" end
  return v
end

local function each_line(text, fn)
  for raw in (text .. "\n"):gmatch("([^\n]*)\n") do fn(raw) end
end

function M.parse_scene(text)
  local theme = {}
  for k, v in pairs(DEFAULT_THEME) do theme[k] = v end
  local sc = {
    id = "scene",
    w = 800,
    h = 600,
    dpi = 1,
    state = "normal",
    active = 1,
    title = "BWRE",
    theme = theme,
    dock = nil,
    tabs = {},
    active_tab = 0,
    menu = { open = 0, items = {} },
    hits = {},
  }

  -- Depth stack for the preorder dock stream: stack[d + 1] is the node at
  -- depth d, or false for a hole (Lua tables cannot hold nil in the middle).
  local stack, top = {}, 0

  each_line(text, function(raw)
    local line = trim(raw)
    if line == "" or line:sub(1, 1) == "#" then return end
    local t = tokenize(line)
    local k = t[1]
    if k == "scene" then
      sc.id = at(t, 2)
      sc.w = M.to_int(at(t, 3))
      sc.h = M.to_int(at(t, 4))
      sc.dpi = M.to_int(at(t, 5))
      sc.state = at(t, 6)
      sc.active = M.to_int(at(t, 7))
      sc.title = (#t > 8) and t[8] or "BWRE"
    elseif k == "theme" then
      for i = 2, #t do
        local kv = t[i]
        local p = kv:find("=", 1, true)
        if p and p > 1 then
          sc.theme[kv:sub(1, p - 1)] = kv:sub(p + 1)
        end
      end
    elseif k == "dock" then
      local depth = M.to_int(at(t, 2))
      local node
      if at(t, 3) == "panel" then
        node = { kind = "panel", name = at(t, 4) }
      else
        node = { kind = "split", axis = at(t, 3), ratio = M.permille(at(t, 4)), children = {} }
      end
      while top > depth do
        stack[top] = nil
        top = top - 1
      end
      if depth == 0 then
        sc.dock = node
      else
        local parent = stack[depth]
        if type(parent) ~= "table" or parent.kind ~= "split" then
          error(string.format("dock: bad parent depth %d", depth))
        end
        parent.children[#parent.children + 1] = node
      end
      while top < depth do
        top = top + 1
        stack[top] = false
      end
      top = top + 1
      stack[top] = node
    elseif k == "tabs" then
      sc.tabs = {}
      for i = 3, #t do sc.tabs[#sc.tabs + 1] = t[i] end
    elseif k == "active" then
      sc.active_tab = M.to_int(at(t, 2))
    elseif k == "menu" then
      sc.menu.open = M.to_int(at(t, 2))
      sc.menu.items = {}
      for i = 4, #t do sc.menu.items[#sc.menu.items + 1] = t[i] end
    elseif k == "hits" then
      sc.hits = {}
    elseif k == "hit" then
      sc.hits[#sc.hits + 1] = { M.to_int(at(t, 2)), M.to_int(at(t, 3)) }
    end
  end)

  return sc
end

function M.parse_events(text)
  local ev = {}
  each_line(text, function(raw)
    local line = trim(raw)
    if line == "" or line:sub(1, 1) == "#" then return end
    local t = tokenize(line)
    ev[#ev + 1] = { type = t[1], a = at(t, 2), b = at(t, 3), c = at(t, 4) }
  end)
  return ev
end

function M.metrics(sc)
  local th = sc.theme
  return {
    titleH = M.to_int(th.titleH),
    tabH = M.to_int(th.tabH),
    panelH = M.to_int(th.panelH),
    statusH = M.to_int(th.statusH),
    splitW = M.to_int(th.splitW),
    btnW = M.to_int(th.btnW),
    radius = M.to_int(th.radius),
  }
end

local function num(v)
  return tostring(math.floor(v))
end

M.num = num

-- Emit rects in the normative order; ratios overrides split ratios by id.
function M.layout(sc, ratios)
  local W, H = sc.w, sc.h
  local m = M.metrics(sc)
  local rects, splits = {}, {}

  local function push(id, role, x, y, w, h)
    rects[#rects + 1] = { id = id, role = role, x = x, y = y, w = w, h = h }
  end

  push("frame", "frame", 0, 0, W, H)
  push("titlebar", "titlebar", 0, 0, W, m.titleH)
  local bw = m.btnW
  push("button.min", "button", W - 3 * bw, 0, bw, m.titleH)
  push("button.max", "button", W - 2 * bw, 0, bw, m.titleH)
  push("button.close", "button", W - bw, 0, bw, m.titleH)
  push("tabstrip", "tabstrip", 0, m.titleH, W, m.tabH)

  local tx = 8
  for i = 1, #sc.tabs do
    local label = sc.tabs[i]
    local len = utf8.len(label) or #label
    local tw = clamp(60 + 7 * len, 120, 220)
    if tx + tw > W - 8 then
      tw = W - 8 - tx
      if tw < 0 then tw = 0 end
    end
    local ty = m.titleH
    push("tab." .. (i - 1), "tab", tx, ty, tw, m.tabH)
    push("tabclose." .. (i - 1), "tabclose", tx + tw - 24, ty + (m.tabH - 16) // 2, 16, 16)
    tx = tx + tw + 2
  end

  push("statusbar", "statusbar", 0, H - m.statusH, W, m.statusH)
  local dy = m.titleH + m.tabH
  local dh = H - dy - m.statusH
  push("docarea", "docarea", 0, dy, W, dh)

  local function walk(node, rect)
    if node.kind == "panel" then
      push("panel." .. node.name, "panel", rect.x, rect.y, rect.w, rect.h)
      push("panelheader." .. node.name, "panelheader", rect.x, rect.y, rect.w, m.panelH)
      return
    end
    local horiz = node.axis == "h"
    local avail = (horiz and rect.w or rect.h) - m.splitW
    local sid = tostring(#splits + 1)
    local ratio = node.ratio
    if ratios and ratios[sid] ~= nil then ratio = ratios[sid] end
    local a = (avail * ratio + 500) // 1000
    local lim = math.min(M.MIN_CHILD, avail)
    a = clamp(a, lim, avail - lim)
    local arect, srect, brect
    if horiz then
      arect = { x = rect.x, y = rect.y, w = a, h = rect.h }
      srect = { x = rect.x + a, y = rect.y, w = m.splitW, h = rect.h }
      brect = { x = rect.x + a + m.splitW, y = rect.y, w = avail - a, h = rect.h }
    else
      arect = { x = rect.x, y = rect.y, w = rect.w, h = a }
      srect = { x = rect.x, y = rect.y + a, w = rect.w, h = m.splitW }
      brect = { x = rect.x, y = rect.y + a + m.splitW, w = rect.w, h = avail - a }
    end
    -- Splitter ids follow emission order, so register the split before
    -- descending: nested splits then get later ids.
    splits[#splits + 1] = { id = sid, axis = node.axis, ratio = ratio,
                            rect = rect, sRect = srect, avail = avail }
    walk(node.children[1], arect)
    push("splitter." .. sid, "splitter", srect.x, srect.y, srect.w, srect.h)
    walk(node.children[2], brect)
  end

  if sc.dock ~= nil then
    walk(sc.dock, { x = 0, y = dy, w = W, h = dh })
  end

  if sc.menu.open ~= 0 then
    local mh, mw = 32, 200
    local n = #sc.menu.items
    push("menu", "menu", 8, m.titleH, mw, mh * n)
    for i = 1, n do
      push("menu." .. (i - 1), "menuitem", 8, m.titleH + (i - 1) * mh, mw, mh)
    end
  end

  return { rects = rects, splits = splits, metrics = m }
end

local function inside(r, x, y)
  return r.x <= x and x < r.x + r.w and r.y <= y and y < r.y + r.h
end

-- Normative priority: menu, resize border, buttons, tabs, splitters, headers...
function M.hit_test(sc, L, x, y, ctx)
  local state = sc.state
  if ctx and ctx.state then state = ctx.state end
  local menu_open = sc.menu.open
  if ctx and ctx.menu ~= nil then menu_open = ctx.menu end

  local by_id = {}
  for _, r in ipairs(L.rects) do by_id[r.id] = r end

  if menu_open ~= 0 then
    local menu = by_id["menu"]
    if menu and inside(menu, x, y) then
      for i = 1, #sc.menu.items do
        local it = by_id["menu." .. (i - 1)]
        if it and inside(it, x, y) then return "menu." .. (i - 1) end
      end
      return "menu"
    end
  end

  if state == "normal" and 0 <= x and x < sc.w and 0 <= y and y < sc.h then
    local e = M.RESIZE
    local left, right = x < e, x >= sc.w - e
    local top, bottom = y < e, y >= sc.h - e
    if top and left then return "resize.nw" end
    if top and right then return "resize.ne" end
    if bottom and left then return "resize.sw" end
    if bottom and right then return "resize.se" end
    if top then return "resize.n" end
    if bottom then return "resize.s" end
    if left then return "resize.w" end
    if right then return "resize.e" end
  end

  for _, rid in ipairs({ "button.close", "button.max", "button.min" }) do
    local r = by_id[rid]
    if r and inside(r, x, y) then return rid end
  end

  for i = 1, #sc.tabs do
    local c = by_id["tabclose." .. (i - 1)]
    if c and inside(c, x, y) then return "tabclose." .. (i - 1) end
    local t = by_id["tab." .. (i - 1)]
    if t and inside(t, x, y) then return "tab." .. (i - 1) end
  end

  for _, s in ipairs(L.splits) do
    if inside(s.sRect, x, y) then return "splitter." .. s.id end
  end

  for _, r in ipairs(L.rects) do
    if r.role == "panelheader" and inside(r, x, y) then
      return "panelheader." .. r.id:sub(13)
    end
  end

  local ts = by_id["tabstrip"]
  if ts and inside(ts, x, y) then return "tabstrip" end
  local tb = by_id["titlebar"]
  if tb and inside(tb, x, y) then return "caption" end
  local sb = by_id["statusbar"]
  if sb and inside(sb, x, y) then return "statusbar" end
  if 0 <= x and x < sc.w and 0 <= y and y < sc.h then return "client" end
  return "outside"
end

local function toggle_max(st, ops)
  if st.state == "maximized" then
    st.state = "normal"
    ops[#ops + 1] = "restore"
  else
    st.state = "maximized"
    ops[#ops + 1] = "maximize"
  end
end

-- Drive the interaction state machine; L lines use the final layout.
function M.run(sc, events)
  local L0 = M.layout(sc)
  local hits = {}
  for _, h in ipairs(sc.hits) do
    hits[#hits + 1] = {
      x = h[1], y = h[2],
      token = M.hit_test(sc, L0, h[1], h[2], { state = sc.state, menu = sc.menu.open }),
    }
  end

  local st = { active = sc.active, state = sc.state, activeTab = sc.active_tab, menu = sc.menu.open }
  local ratios = {}
  for _, s in ipairs(L0.splits) do ratios[s.id] = s.ratio end

  local ops = {}
  local drag, hover = nil, nil
  local W = sc.w

  for _, e in ipairs(events) do
    local x, y = M.to_int(e.a), M.to_int(e.b)
    local typ = e.type

    if typ == "down" then
      local tok = M.hit_test(sc, M.layout(sc, ratios), x, y, { state = st.state, menu = st.menu })
      if st.active == 0 then
        st.active = 1
        ops[#ops + 1] = "activate"
      end
      if st.menu ~= 0 and tok:sub(1, 4) ~= "menu" then
        st.menu = 0
        ops[#ops + 1] = "menu.close"
        tok = M.hit_test(sc, M.layout(sc, ratios), x, y, { state = st.state, menu = st.menu })
      end
      if tok == "caption" or tok == "tabstrip" then
        drag = { mode = "move", lastX = x, lastY = y, snapped = false }
        ops[#ops + 1] = "drag.start move"
      elseif tok:sub(1, 7) == "resize." then
        drag = { mode = "resize", edge = tok:sub(8), lastX = x, lastY = y }
        ops[#ops + 1] = "resize.start " .. drag.edge
      elseif tok == "button.min" then
        st.state = "minimized"
        ops[#ops + 1] = "minimize"
      elseif tok == "button.max" then
        toggle_max(st, ops)
      elseif tok == "button.close" then
        ops[#ops + 1] = "close"
      elseif tok:sub(1, 9) == "tabclose." then
        local i = M.to_int(tok:sub(10))
        ops[#ops + 1] = "close-tab " .. num(i)
        local kept = {}
        for k = 1, #sc.tabs do
          if k - 1 ~= i then kept[#kept + 1] = sc.tabs[k] end
        end
        local nsc = {}
        for k, v in pairs(sc) do nsc[k] = v end
        nsc.tabs = kept
        sc = nsc
        local hi = #sc.tabs - 1
        if hi < 0 then hi = 0 end
        st.activeTab = clamp(st.activeTab, 0, hi)
        if #sc.tabs == 0 then ops[#ops + 1] = "close" end
      elseif tok:sub(1, 4) == "tab." then
        st.activeTab = M.to_int(tok:sub(5))
        ops[#ops + 1] = "activate-tab " .. num(st.activeTab)
      elseif tok:sub(1, 9) == "splitter." then
        local sid = tok:sub(10)
        drag = { mode = "splitter", sid = sid, lastX = x, lastY = y }
        ops[#ops + 1] = "splitter.start " .. sid
      elseif tok:sub(1, 12) == "panelheader." then
        ops[#ops + 1] = "panel.drag " .. tok:sub(13)
      elseif tok:sub(1, 5) == "menu." then
        ops[#ops + 1] = "menu.command " .. tok:sub(6)
        st.menu = 0
      end

    elseif typ == "move" then
      if drag and drag.mode == "move" then
        local dx, dy = x - drag.lastX, y - drag.lastY
        drag.lastX, drag.lastY = x, y
        ops[#ops + 1] = "window.move " .. num(dx) .. " " .. num(dy)
        -- Snap latch: only the first qualifying edge fires per drag.
        if not drag.snapped then
          if y <= 6 then
            ops[#ops + 1] = "snap.top"
            drag.snapped = true
          elseif x <= 6 then
            ops[#ops + 1] = "snap.left"
            drag.snapped = true
          elseif x >= W - 6 then
            ops[#ops + 1] = "snap.right"
            drag.snapped = true
          end
        end
      elseif drag and drag.mode == "resize" then
        local dx, dy = x - drag.lastX, y - drag.lastY
        drag.lastX, drag.lastY = x, y
        ops[#ops + 1] = "resize " .. drag.edge .. " " .. num(dx) .. " " .. num(dy)
      elseif drag and drag.mode == "splitter" then
        local Lc = M.layout(sc, ratios)
        local sp = nil
        for _, s in ipairs(Lc.splits) do
          if s.id == drag.sid then sp = s end
        end
        if sp and sp.avail > 0 then
          local pos
          if sp.axis == "h" then
            pos = x - sp.rect.x
          else
            pos = y - sp.rect.y
          end
          local ratio = clamp((1000 * pos + sp.avail // 2) // sp.avail, 200, 800)
          ratios[drag.sid] = ratio
          ops[#ops + 1] = "splitter " .. drag.sid .. " " .. num(ratio)
        end
      else
        local tok = M.hit_test(sc, M.layout(sc, ratios), x, y, { state = st.state, menu = st.menu })
        if tok ~= hover then
          hover = tok
          ops[#ops + 1] = "hover " .. tok
        end
      end

    elseif typ == "up" then
      if drag then
        ops[#ops + 1] = (drag.mode == "move" and "drag" or drag.mode) .. ".end"
        drag = nil
      end

    elseif typ == "dbl" then
      local tok = M.hit_test(sc, M.layout(sc, ratios), x, y, { state = st.state, menu = st.menu })
      if tok == "caption" or tok == "tabstrip" then toggle_max(st, ops) end

    elseif typ == "key" then
      if e.a == "Escape" and st.menu ~= 0 then
        st.menu = 0
        ops[#ops + 1] = "menu.close"
      elseif e.a == "F11" then
        toggle_max(st, ops)
      end
    end
  end

  local L = M.layout(sc, ratios)
  local lines = {}
  for _, r in ipairs(L.rects) do
    lines[#lines + 1] = table.concat({ "L", r.id, r.role, num(r.x), num(r.y), num(r.w), num(r.h) }, " ")
  end
  for _, h in ipairs(hits) do
    lines[#lines + 1] = table.concat({ "H", num(h.x), num(h.y), h.token }, " ")
  end
  for _, o in ipairs(ops) do
    lines[#lines + 1] = "O " .. o
  end
  local parts = {}
  for _, s in ipairs(L.splits) do
    parts[#parts + 1] = s.id .. ":" .. num(ratios[s.id])
  end
  local rat = #parts > 0 and table.concat(parts, ";") or "-"
  lines[#lines + 1] = "S active=" .. (st.active == 0 and "0" or "1")
    .. " state=" .. st.state .. " tab=" .. num(st.activeTab)
    .. " menu=" .. num(st.menu) .. " ratios=" .. rat

  return { lines = lines, state = st, ratios = ratios, ops = ops, hits = hits, layout = L }
end

function M.canonical(sc, events, lang)
  local res = M.run(sc, events)
  local out = { M.SPEC .. " " .. (lang or "lua") }
  for _, l in ipairs(res.lines) do out[#out + 1] = l end
  out[#out + 1] = "END"
  return table.concat(out, "\n") .. "\n"
end

return M
