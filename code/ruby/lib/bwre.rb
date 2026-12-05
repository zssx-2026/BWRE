# frozen_string_literal: true
#
# BWRE/1 - Built-in Window Rendering Engine, Ruby port.
#
# Library API (pure functions, no I/O):
#
#   BWRE.parse_scene(text)         -> scene Hash
#   BWRE.parse_events(text)        -> [event Hash]
#   BWRE.layout(scene, ratios)     -> { 'rects' => [...], 'splits' => [...] }
#   BWRE.hit_test(scene, lay, x, y, ctx) -> token String
#   BWRE.run(scene, events)        -> { 'lines' => [...], ... }
#   BWRE.canonical(scene, events, lang) -> String
#
# Layout is integer-only: ratios are permille integers (0.72 -> 720) and a
# child extent is floor((avail*permille + 500) / 1000). Ruby's Integer#/ already
# floors towards negative infinity, so no float ever appears here.

module BWRE
  SPEC = 'BWRE/1'
  MIN_CHILD = 120
  RESIZE = 6
  WS = " \t\r\n\f\v"

  DEFAULT_THEME = {
    'bg' => '#1b1b1b', 'chrome' => '#2b2b2b', 'border' => '#0e0e0e',
    'text' => '#d6d6d6', 'accent' => '#2d7ff9', 'panel' => '#232323',
    'panelHeader' => '#2f2f2f', 'tabActive' => '#3a3a3a', 'tabIdle' => '#262626',
    'btnHover' => '#3f3f3f', 'radius' => '8', 'titleH' => '40', 'tabH' => '32',
    'panelH' => '28', 'statusH' => '24', 'splitW' => '6', 'btnW' => '46'
  }.freeze

  module_function

  def clamp(v, lo, hi)
    return lo if v < lo
    return hi if v > hi

    v
  end

  # Strip only ASCII whitespace so every port tokenises identically.
  def ws_strip(s)
    s.to_s.sub(/\A[ \t\r\n\f\v]+/, '').sub(/[ \t\r\n\f\v]+\z/, '')
  end

  # Truncate-towards-zero integer parse of a leading decimal (never a float).
  def to_int(s)
    return 0 if s.nil?

    s = ws_strip(s)
    i = 0
    n = s.length
    sign = 1
    if i < n && (s[i] == '+' || s[i] == '-')
      sign = -1 if s[i] == '-'
      i += 1
    end
    start = i
    i += 1 while i < n && s[i] >= '0' && s[i] <= '9'
    digits = s[start...i]
    return 0 if digits.nil? || digits.empty?

    sign * digits.to_i
  end

  # Decimal string -> permille integer (0.72 -> 720) by digit slicing.
  def permille(s)
    s = ws_strip(s)
    neg = false
    if s.start_with?('-')
      neg = true
      s = s[1..]
    end
    dot = s.index('.')
    ip = dot.nil? ? s : s[0...dot]
    fp = dot.nil? ? '' : s[(dot + 1)..]
    ip = '0' if ip.empty?
    fp = (fp + '000')[0, 3]
    v = to_int(ip) * 1000 + to_int(fp)
    neg ? -v : v
  end

  def tokenize(line)
    out = []
    i = 0
    n = line.length
    while i < n
      i += 1 while i < n && WS.include?(line[i])
      break if i >= n

      if line[i] == '"'
        i += 1
        buf = +''
        while i < n && line[i] != '"'
          i += 1 if line[i] == '\\' && i + 1 < n
          buf << line[i]
          i += 1
        end
        i += 1
        out << buf
      else
        start = i
        i += 1 while i < n && !WS.include?(line[i])
        out << line[start...i]
      end
    end
    out
  end

  def at(t, i)
    i < t.length ? t[i] : ''
  end

  def parse_scene(text)
    sc = {
      'id' => 'scene', 'w' => 800, 'h' => 600, 'dpi' => 1, 'state' => 'normal',
      'active' => 1, 'title' => 'BWRE', 'theme' => DEFAULT_THEME.dup, 'dock' => nil,
      'tabs' => [], 'active_tab' => 0, 'menu' => { 'open' => 0, 'items' => [] }, 'hits' => []
    }
    stack = []
    text.split(/\r?\n/).each do |raw|
      line = ws_strip(raw)
      next if line.empty? || line.start_with?('#')

      t = tokenize(line)
      case t[0]
      when 'scene'
        sc['id'] = at(t, 1)
        sc['w'] = to_int(at(t, 2))
        sc['h'] = to_int(at(t, 3))
        sc['dpi'] = to_int(at(t, 4))
        sc['state'] = at(t, 5)
        sc['active'] = to_int(at(t, 6))
        sc['title'] = t.length > 7 ? t[7] : 'BWRE'
      when 'theme'
        (t[1..] || []).each do |kv|
          p = kv.index('=')
          sc['theme'][kv[0...p]] = kv[(p + 1)..] if p && p.positive?
        end
      when 'dock'
        depth = to_int(at(t, 1))
        node = if at(t, 2) == 'panel'
                 { 'kind' => 'panel', 'name' => at(t, 3) }
               else
                 { 'kind' => 'split', 'axis' => at(t, 2), 'ratio' => permille(at(t, 3)),
                   'children' => [] }
               end
        stack.pop while stack.length > depth
        if depth.zero?
          sc['dock'] = node
        else
          parent = depth - 1 < stack.length ? stack[depth - 1] : nil
          raise "dock: bad parent depth #{depth}" if parent.nil? || parent['kind'] != 'split'

          parent['children'] << node
        end
        stack << nil while stack.length < depth
        stack << node
      when 'tabs'
        sc['tabs'] = t[2..] || []
      when 'active'
        sc['active_tab'] = to_int(at(t, 1))
      when 'menu'
        sc['menu']['open'] = to_int(at(t, 1))
        sc['menu']['items'] = t[3..] || []
      when 'hits'
        sc['hits'] = []
      when 'hit'
        sc['hits'] << [to_int(at(t, 1)), to_int(at(t, 2))]
      end
    end
    sc
  end

  def parse_events(text)
    ev = []
    text.split(/\r?\n/).each do |raw|
      line = ws_strip(raw)
      next if line.empty? || line.start_with?('#')

      t = tokenize(line)
      ev << { 'type' => t[0], 'a' => at(t, 1), 'b' => at(t, 2), 'c' => at(t, 3) }
    end
    ev
  end

  def metrics(sc)
    th = sc['theme']
    {
      'titleH' => to_int(th['titleH']), 'tabH' => to_int(th['tabH']),
      'panelH' => to_int(th['panelH']), 'statusH' => to_int(th['statusH']),
      'splitW' => to_int(th['splitW']), 'btnW' => to_int(th['btnW']),
      'radius' => to_int(th['radius'])
    }
  end

  def layout(sc, ratios = nil)
    w = sc['w']
    h = sc['h']
    m = metrics(sc)
    rects = []
    splits = []
    push = lambda do |rid, role, x, y, rw, rh|
      rects << { 'id' => rid, 'role' => role, 'x' => x, 'y' => y, 'w' => rw, 'h' => rh }
    end

    push.call('frame', 'frame', 0, 0, w, h)
    push.call('titlebar', 'titlebar', 0, 0, w, m['titleH'])
    bw = m['btnW']
    push.call('button.min', 'button', w - 3 * bw, 0, bw, m['titleH'])
    push.call('button.max', 'button', w - 2 * bw, 0, bw, m['titleH'])
    push.call('button.close', 'button', w - bw, 0, bw, m['titleH'])
    push.call('tabstrip', 'tabstrip', 0, m['titleH'], w, m['tabH'])

    tx = 8
    sc['tabs'].each_with_index do |label, i|
      tw = clamp(60 + 7 * label.length, 120, 220)
      tw = [0, w - 8 - tx].max if tx + tw > w - 8
      ty = m['titleH']
      push.call("tab.#{i}", 'tab', tx, ty, tw, m['tabH'])
      push.call("tabclose.#{i}", 'tabclose', tx + tw - 24, ty + (m['tabH'] - 16) / 2, 16, 16)
      tx += tw + 2
    end

    push.call('statusbar', 'statusbar', 0, h - m['statusH'], w, m['statusH'])
    dy = m['titleH'] + m['tabH']
    dh = h - dy - m['statusH']
    push.call('docarea', 'docarea', 0, dy, w, dh)

    walk = nil
    walk = lambda do |node, rect|
      if node['kind'] == 'panel'
        push.call("panel.#{node['name']}", 'panel', rect['x'], rect['y'], rect['w'], rect['h'])
        push.call("panelheader.#{node['name']}", 'panelheader', rect['x'], rect['y'],
                  rect['w'], m['panelH'])
        next
      end
      horiz = node['axis'] == 'h'
      avail = (horiz ? rect['w'] : rect['h']) - m['splitW']
      sid = (splits.length + 1).to_s
      ratio = ratios && ratios.key?(sid) ? ratios[sid] : node['ratio']
      a = (avail * ratio + 500) / 1000
      lim = [MIN_CHILD, avail].min
      a = clamp(a, lim, avail - lim)
      if horiz
        arect = { 'x' => rect['x'], 'y' => rect['y'], 'w' => a, 'h' => rect['h'] }
        srect = { 'x' => rect['x'] + a, 'y' => rect['y'], 'w' => m['splitW'], 'h' => rect['h'] }
        brect = { 'x' => rect['x'] + a + m['splitW'], 'y' => rect['y'],
                  'w' => avail - a, 'h' => rect['h'] }
      else
        arect = { 'x' => rect['x'], 'y' => rect['y'], 'w' => rect['w'], 'h' => a }
        srect = { 'x' => rect['x'], 'y' => rect['y'] + a, 'w' => rect['w'], 'h' => m['splitW'] }
        brect = { 'x' => rect['x'], 'y' => rect['y'] + a + m['splitW'],
                  'w' => rect['w'], 'h' => avail - a }
      end
      # register the split before descending so nested splitters get later ids
      splits << { 'id' => sid, 'axis' => node['axis'], 'ratio' => ratio,
                  'rect' => rect, 'sRect' => srect, 'avail' => avail }
      walk.call(node['children'][0], arect)
      push.call("splitter.#{sid}", 'splitter', srect['x'], srect['y'], srect['w'], srect['h'])
      walk.call(node['children'][1], brect)
    end

    walk.call(sc['dock'], { 'x' => 0, 'y' => dy, 'w' => w, 'h' => dh }) if sc['dock']

    if sc['menu']['open'] != 0
      mh = 32
      mw = 200
      push.call('menu', 'menu', 8, m['titleH'], mw, mh * sc['menu']['items'].length)
      sc['menu']['items'].each_index do |i|
        push.call("menu.#{i}", 'menuitem', 8, m['titleH'] + i * mh, mw, mh)
      end
    end

    { 'rects' => rects, 'splits' => splits, 'metrics' => m }
  end

  def inside(r, x, y)
    x >= r['x'] && y >= r['y'] && x < r['x'] + r['w'] && y < r['y'] + r['h']
  end

  def hit_test(sc, lay, x, y, ctx = nil)
    state = ctx && ctx['state'] ? ctx['state'] : sc['state']
    menu_open = ctx && !ctx['menu'].nil? ? ctx['menu'] : sc['menu']['open']
    by_id = {}
    lay['rects'].each { |r| by_id[r['id']] = r }

    if menu_open != 0
      menu = by_id['menu']
      if menu && inside(menu, x, y)
        sc['menu']['items'].each_index do |i|
          it = by_id["menu.#{i}"]
          return "menu.#{i}" if it && inside(it, x, y)
        end
        return 'menu'
      end
    end

    if state == 'normal' && x >= 0 && x < sc['w'] && y >= 0 && y < sc['h']
      e = RESIZE
      l = x < e
      r = x >= sc['w'] - e
      t = y < e
      b = y >= sc['h'] - e
      return 'resize.nw' if t && l
      return 'resize.ne' if t && r
      return 'resize.sw' if b && l
      return 'resize.se' if b && r
      return 'resize.n' if t
      return 'resize.s' if b
      return 'resize.w' if l
      return 'resize.e' if r
    end

    %w[button.close button.max button.min].each do |rid|
      r = by_id[rid]
      return rid if r && inside(r, x, y)
    end

    sc['tabs'].each_index do |i|
      c = by_id["tabclose.#{i}"]
      return "tabclose.#{i}" if c && inside(c, x, y)

      t = by_id["tab.#{i}"]
      return "tab.#{i}" if t && inside(t, x, y)
    end

    lay['splits'].each { |s| return "splitter.#{s['id']}" if inside(s['sRect'], x, y) }

    lay['rects'].each do |r|
      return "panelheader.#{r['id'][12..]}" if r['role'] == 'panelheader' && inside(r, x, y)
    end

    ts = by_id['tabstrip']
    return 'tabstrip' if ts && inside(ts, x, y)

    tb = by_id['titlebar']
    return 'caption' if tb && inside(tb, x, y)

    sb = by_id['statusbar']
    return 'statusbar' if sb && inside(sb, x, y)

    return 'client' if x >= 0 && y >= 0 && x < sc['w'] && y < sc['h']

    'outside'
  end

  def run(sc, events)
    l0 = layout(sc)
    hits = sc['hits'].map do |hx, hy|
      { 'x' => hx, 'y' => hy,
        'token' => hit_test(sc, l0, hx, hy,
                            { 'state' => sc['state'], 'menu' => sc['menu']['open'] }) }
    end

    st = { 'active' => sc['active'], 'state' => sc['state'],
           'activeTab' => sc['active_tab'], 'menu' => sc['menu']['open'] }
    ratios = {}
    l0['splits'].each { |s| ratios[s['id']] = s['ratio'] }
    ops = []
    drag = nil
    hover = nil
    w = sc['w']

    events.each do |e|
      x = to_int(e['a'])
      y = to_int(e['b'])
      case e['type']
      when 'down'
        tok = hit_test(sc, layout(sc, ratios), x, y, { 'state' => st['state'], 'menu' => st['menu'] })
        unless st['active'] != 0
          st['active'] = 1
          ops << 'activate'
        end
        if st['menu'] != 0 && !tok.start_with?('menu')
          st['menu'] = 0
          ops << 'menu.close'
          tok = hit_test(sc, layout(sc, ratios), x, y,
                         { 'state' => st['state'], 'menu' => st['menu'] })
        end
        if tok == 'caption' || tok == 'tabstrip'
          drag = { 'mode' => 'move', 'lastX' => x, 'lastY' => y, 'snapped' => false }
          ops << 'drag.start move'
        elsif tok.start_with?('resize.')
          drag = { 'mode' => 'resize', 'edge' => tok[7..], 'lastX' => x, 'lastY' => y }
          ops << "resize.start #{drag['edge']}"
        elsif tok == 'button.min'
          st['state'] = 'minimized'
          ops << 'minimize'
        elsif tok == 'button.max'
          if st['state'] == 'maximized'
            st['state'] = 'normal'
            ops << 'restore'
          else
            st['state'] = 'maximized'
            ops << 'maximize'
          end
        elsif tok == 'button.close'
          ops << 'close'
        elsif tok.start_with?('tabclose.')
          i = to_int(tok[9..])
          ops << "close-tab #{i}"
          tabs = sc['tabs'].dup
          tabs.delete_at(i)
          sc = sc.merge('tabs' => tabs)
          st['activeTab'] = clamp(st['activeTab'], 0, [0, sc['tabs'].length - 1].max)
          ops << 'close' if sc['tabs'].empty?
        elsif tok.start_with?('tab.')
          st['activeTab'] = to_int(tok[4..])
          ops << "activate-tab #{st['activeTab']}"
        elsif tok.start_with?('splitter.')
          sid = tok[9..]
          drag = { 'mode' => 'splitter', 'sid' => sid, 'lastX' => x, 'lastY' => y }
          ops << "splitter.start #{sid}"
        elsif tok.start_with?('panelheader.')
          ops << "panel.drag #{tok[12..]}"
        elsif tok.start_with?('menu.')
          ops << "menu.command #{tok[5..]}"
          st['menu'] = 0
        end
      when 'move'
        if drag && drag['mode'] == 'move'
          dx = x - drag['lastX']
          dy = y - drag['lastY']
          drag['lastX'] = x
          drag['lastY'] = y
          ops << "window.move #{dx} #{dy}"
          # snap latch: the first qualifying edge fires once per drag
          unless drag['snapped']
            if y <= 6
              ops << 'snap.top'
              drag['snapped'] = true
            elsif x <= 6
              ops << 'snap.left'
              drag['snapped'] = true
            elsif x >= w - 6
              ops << 'snap.right'
              drag['snapped'] = true
            end
          end
        elsif drag && drag['mode'] == 'resize'
          dx = x - drag['lastX']
          dy = y - drag['lastY']
          drag['lastX'] = x
          drag['lastY'] = y
          ops << "resize #{drag['edge']} #{dx} #{dy}"
        elsif drag && drag['mode'] == 'splitter'
          lc = layout(sc, ratios)
          sp = lc['splits'].find { |s| s['id'] == drag['sid'] }
          if sp && sp['avail'] > 0
            pos = sp['axis'] == 'h' ? x - sp['rect']['x'] : y - sp['rect']['y']
            ratio = clamp((1000 * pos + sp['avail'] / 2) / sp['avail'], 200, 800)
            ratios[drag['sid']] = ratio
            ops << "splitter #{drag['sid']} #{ratio}"
          end
        else
          tok = hit_test(sc, layout(sc, ratios), x, y,
                         { 'state' => st['state'], 'menu' => st['menu'] })
          if tok != hover
            hover = tok
            ops << "hover #{tok}"
          end
        end
      when 'up'
        if drag
          ops << "#{drag['mode'] == 'move' ? 'drag' : drag['mode']}.end"
          drag = nil
        end
      when 'dbl'
        tok = hit_test(sc, layout(sc, ratios), x, y, { 'state' => st['state'], 'menu' => st['menu'] })
        if tok == 'caption' || tok == 'tabstrip'
          if st['state'] == 'maximized'
            st['state'] = 'normal'
            ops << 'restore'
          else
            st['state'] = 'maximized'
            ops << 'maximize'
          end
        end
      when 'key'
        if e['a'] == 'Escape' && st['menu'] != 0
          st['menu'] = 0
          ops << 'menu.close'
        elsif e['a'] == 'F11'
          if st['state'] == 'maximized'
            st['state'] = 'normal'
            ops << 'restore'
          else
            st['state'] = 'maximized'
            ops << 'maximize'
          end
        end
      end
    end

    lay = layout(sc, ratios)
    lines = []
    lay['rects'].each do |r|
      lines << ['L', r['id'], r['role'], r['x'], r['y'], r['w'], r['h']].join(' ')
    end
    hits.each { |h| lines << ['H', h['x'], h['y'], h['token']].join(' ') }
    ops.each { |o| lines << "O #{o}" }
    rat = lay['splits'].map { |s| "#{s['id']}:#{ratios[s['id']]}" }.join(';')
    rat = '-' if rat.empty?
    lines << "S active=#{st['active'] != 0 ? 1 : 0} state=#{st['state']} tab=#{st['activeTab']} " \
             "menu=#{st['menu']} ratios=#{rat}"
    { 'lines' => lines, 'state' => st, 'ratios' => ratios, 'ops' => ops, 'hits' => hits,
      'layout' => lay }
  end

  def canonical(sc, events, lang = 'ruby')
    res = run(sc, events)
    ([SPEC + ' ' + lang] + res['lines'] + ['END']).join("\n") + "\n"
  end
end
