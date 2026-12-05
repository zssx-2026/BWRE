! BWRE/1 engine -- Fortran 2008 port of spec/reference/engine.mjs
!
! Deterministic layout / hit-test / interaction state machine for Adobe-style
! self-rendered windows. All arithmetic is integer; split ratios are permille
! integers (0.72 -> 720) parsed from the decimal string, never from a float.
!
! Library surface: load_scene / load_events / layout_of / hit_test / run_engine /
! canonical (scene + events -> canonical text).
! CLI surface: run_cli (thin wrapper, see bwre_cli.f90).
module bwre_engine
  implicit none
  private

  public :: scene_t, lay_t, ev_t, tok_t
  public :: permille, tokenize, to_int, itoa, floordiv
  public :: load_scene, load_events, layout_of, hit_test, run_engine, run_cli, canonical

  integer, parameter :: MAXTOK   = 64
  integer, parameter :: MAXLEN   = 256
  integer, parameter :: MAXLINE  = 640
  integer, parameter :: MAXRECT  = 192
  integer, parameter :: MAXSPLIT = 64
  integer, parameter :: MAXNODE  = 64
  integer, parameter :: MAXTAB   = 32
  integer, parameter :: MAXHIT   = 96
  integer, parameter :: MAXOP    = 384
  integer, parameter :: MAXLINES = 768
  integer, parameter :: MIN_CHILD = 120
  integer, parameter :: RESIZE    = 6

  type :: tok_t
     character(len=MAXLEN) :: s(MAXTOK)
     integer :: n = 0
  end type

  type :: rect_t
     character(len=MAXLEN) :: id
     character(len=MAXLEN) :: role
     integer :: x = 0, y = 0, w = 0, h = 0
  end type

  ! One split node. The node rect (rx..rh) is needed again by the splitter drag:
  ! the ratio is measured from the splitter origin, the length from the node.
  type :: split_t
     character(len=MAXLEN) :: id
     character(len=1) :: axis = 'h'
     integer :: ratio = 500
     integer :: rx = 0, ry = 0, rw = 0, rh = 0
     integer :: sx = 0, sy = 0, sw = 0, sh = 0
     integer :: avail = 0
  end type

  type :: node_t
     logical :: is_panel = .true.
     character(len=1) :: axis = 'h'
     integer :: ratio = 500
     character(len=MAXLEN) :: name
     integer :: child(2) = 0
     integer :: nchild = 0
  end type

  type :: theme_t
     integer :: titleH = 40
     integer :: tabH = 32
     integer :: panelH = 28
     integer :: statusH = 24
     integer :: splitW = 6
     integer :: btnW = 46
     integer :: radius = 8
  end type

  type :: scene_t
     character(len=MAXLEN) :: id
     integer :: w = 800, h = 600, dpi = 1
     character(len=MAXLEN) :: state
     integer :: active = 1
     character(len=MAXLEN) :: title
     type(theme_t) :: th
     type(node_t) :: nodes(MAXNODE)
     integer :: nnodes = 0
     integer :: root = 0
     integer :: stack(MAXNODE) = 0
     character(len=MAXLEN) :: tabs(MAXTAB)
     integer :: ntabs = 0
     integer :: activeTab = 0
     integer :: menu_open = 0
     integer :: menu_n = 0
     character(len=MAXLEN) :: menu_items(MAXTAB)
     integer :: nhits = 0
     integer :: hitx(MAXHIT) = 0
     integer :: hity(MAXHIT) = 0
  end type

  type :: lay_t
     type(rect_t) :: rects(MAXRECT)
     integer :: nrect = 0
     type(split_t) :: splits(MAXSPLIT)
     integer :: nsplit = 0
  end type

  type :: ev_t
     character(len=MAXLEN) :: etype
     character(len=MAXLEN) :: a
     character(len=MAXLEN) :: b
     character(len=MAXLEN) :: c
  end type

contains

  logical function is_space(c) result(v)
    character(len=1), intent(in) :: c
    v = (c == ' ' .or. c == achar(9) .or. c == achar(13))
  end function is_space

  ! floor(n/d) for either sign: Fortran integer division truncates toward zero,
  ! while the spec is defined with floor().
  integer function floordiv(n, d) result(q)
    integer, intent(in) :: n, d
    q = n / d
    if (mod(n, d) /= 0) then
       if ((n < 0) .neqv. (d < 0)) q = q - 1
    end if
  end function floordiv

  ! Canonical decimal: no leading zeros, no plus sign, "0" for zero.
  function itoa(n) result(s)
    integer, intent(in) :: n
    character(len=24) :: s
    write(s, '(I0)') n
  end function itoa

  integer function to_int(s) result(v)
    character(len=*), intent(in) :: s
    integer :: ios
    v = 0
    read(s, *, iostat=ios) v
    if (ios /= 0) v = 0
  end function to_int

  ! permille("0.72") = 720, by decimal string parsing (SPEC section 2).
  integer function permille(s0) result(v)
    character(len=*), intent(in) :: s0
    character(len=MAXLEN) :: s
    integer :: dot, ip, fp
    logical :: neg
    s = trim(adjustl(s0))
    neg = .false.
    if (len_trim(s) > 0) then
       if (s(1:1) == '-') then
          neg = .true.
          s = adjustl(s(2:))
       end if
    end if
    dot = index(trim(s), '.')
    if (dot < 1) then
       ip = to_int(s)
       fp = 0
    else
       if (dot == 1) then
          ip = 0
       else
          ip = to_int(s(1:dot - 1))
       end if
       fp = to_int(pad3(s(dot + 1:)))
    end if
    v = ip * 1000 + fp
    if (neg) v = -v
  end function permille

  ! first three fractional digits, right padded with '0'
  function pad3(s) result(r)
    character(len=*), intent(in) :: s
    character(len=3) :: r
    integer :: n
    n = len_trim(s)
    r = '000'
    if (n >= 3) then
       r = s(1:3)
    else if (n > 0) then
       r(1:n) = s(1:n)
    end if
  end function pad3

  ! Whitespace tokenizer; a token may be double quoted, \" is a literal quote.
  subroutine tokenize(line, t)
    character(len=*), intent(in) :: line
    type(tok_t), intent(out) :: t
    integer :: i, n, j
    character(len=1) :: c
    t%n = 0
    n = len_trim(line)
    i = 1
    do while (i <= n)
       c = line(i:i)
       if (is_space(c)) then
          i = i + 1
       else if (c == '"') then
          i = i + 1
          if (t%n < MAXTOK) then
             t%n = t%n + 1
             t%s(t%n) = ''
             j = 0
             do while (i <= n .and. line(i:i) /= '"')
                if (line(i:i) == '\' .and. i < n) i = i + 1
                if (j < MAXLEN) then
                   j = j + 1
                   t%s(t%n)(j:j) = line(i:i)
                end if
                i = i + 1
             end do
             i = i + 1
          else
             do while (i <= n .and. line(i:i) /= '"')
                i = i + 1
             end do
             i = i + 1
          end if
       else
          if (t%n < MAXTOK) then
             t%n = t%n + 1
             t%s(t%n) = ''
             j = 0
             do while (i <= n .and. .not. is_space(line(i:i)))
                if (j < MAXLEN) then
                   j = j + 1
                   t%s(t%n)(j:j) = line(i:i)
                end if
                i = i + 1
             end do
          else
             do while (i <= n .and. .not. is_space(line(i:i)))
                i = i + 1
             end do
          end if
       end if
    end do
  end subroutine tokenize

  subroutine load_scene(path, sc)
    character(len=*), intent(in) :: path
    type(scene_t), intent(out) :: sc
    integer :: u, ios
    character(len=MAXLINE) :: line
    open(newunit=u, file=path, status='old', action='read', iostat=ios)
    if (ios /= 0) then
       write(0, '(A)') 'bwre: cannot open scene: ' // trim(path)
       stop 2
    end if
    do
       read(u, '(A)', iostat=ios) line
       if (ios /= 0) exit
       call scene_line(sc, line)
    end do
    close(u)
  end subroutine load_scene

  subroutine scene_line(sc, raw)
    type(scene_t), intent(inout) :: sc
    character(len=*), intent(in) :: raw
    type(tok_t) :: t
    character(len=MAXLINE) :: line
    integer :: k, p, depth, i, parent, stklen
    character(len=MAXLEN) :: key, val
    line = adjustl(raw)
    if (len_trim(line) == 0) return
    if (line(1:1) == '#') return
    call tokenize(line, t)
    if (t%n == 0) return
    select case (trim(t%s(1)))
    case ('scene')
       if (t%n >= 2) sc%id = t%s(2)
       if (t%n >= 3) sc%w = to_int(t%s(3))
       if (t%n >= 4) sc%h = to_int(t%s(4))
       if (t%n >= 5) sc%dpi = to_int(t%s(5))
       if (t%n >= 6) sc%state = t%s(6)
       if (t%n >= 7) sc%active = to_int(t%s(7))
       if (t%n >= 8) sc%title = t%s(8)
    case ('theme')
       do k = 2, t%n
          p = index(t%s(k), '=')
          if (p > 1) then
             key = t%s(k)(1:p - 1)
             val = t%s(k)(p + 1:)
             select case (trim(key))
             case ('titleH');  sc%th%titleH  = to_int(val)
             case ('tabH');    sc%th%tabH    = to_int(val)
             case ('panelH');  sc%th%panelH  = to_int(val)
             case ('statusH'); sc%th%statusH = to_int(val)
             case ('splitW');  sc%th%splitW  = to_int(val)
             case ('btnW');    sc%th%btnW    = to_int(val)
             case ('radius');  sc%th%radius  = to_int(val)
             end select
          end if
       end do
    case ('dock')
       if (t%n < 3) return
       depth = to_int(t%s(2))
       if (sc%nnodes >= MAXNODE) then
          write(0, '(A)') 'bwre: dock tree too large'
          stop 3
       end if
       sc%nnodes = sc%nnodes + 1
       i = sc%nnodes
       sc%nodes(i)%nchild = 0
       sc%nodes(i)%child = 0
       if (trim(t%s(3)) == 'panel') then
          sc%nodes(i)%is_panel = .true.
          if (t%n >= 4) sc%nodes(i)%name = t%s(4)
       else
          sc%nodes(i)%is_panel = .false.
          sc%nodes(i)%axis = t%s(3)(1:1)
          if (t%n >= 4) sc%nodes(i)%ratio = permille(t%s(4))
       end if
       ! The dock stack mirrors the reference parser: pop down to the node depth,
       ! then the parent is the node last seen one level up.
       stklen = 0
       do k = 1, MAXNODE
          if (sc%stack(k) /= 0) stklen = k
       end do
       do while (stklen > depth)
          sc%stack(stklen) = 0
          stklen = stklen - 1
       end do
       if (depth == 0) then
          sc%root = i
       else
          if (depth > stklen) then
             write(0, '(A)') 'bwre: dock: bad parent depth'
             stop 3
          end if
          parent = sc%stack(depth)
          if (parent == 0 .or. sc%nodes(parent)%is_panel) then
             write(0, '(A)') 'bwre: dock: bad parent'
             stop 3
          end if
          sc%nodes(parent)%nchild = sc%nodes(parent)%nchild + 1
          if (sc%nodes(parent)%nchild > 2) then
             write(0, '(A)') 'bwre: dock: split needs exactly two children'
             stop 3
          end if
          sc%nodes(parent)%child(sc%nodes(parent)%nchild) = i
       end if
       sc%stack(depth + 1) = i
    case ('tabs')
       sc%ntabs = max(0, min(t%n - 2, MAXTAB))
       do k = 1, sc%ntabs
          sc%tabs(k) = t%s(k + 2)
       end do
    case ('active')
       if (t%n >= 2) sc%activeTab = to_int(t%s(2))
    case ('menu')
       if (t%n >= 2) sc%menu_open = to_int(t%s(2))
       sc%menu_n = max(0, min(t%n - 3, MAXTAB))
       do k = 1, sc%menu_n
          sc%menu_items(k) = t%s(k + 3)
       end do
    case ('hits')
       sc%nhits = 0
    case ('hit')
       if (t%n >= 3 .and. sc%nhits < MAXHIT) then
          sc%nhits = sc%nhits + 1
          sc%hitx(sc%nhits) = to_int(t%s(2))
          sc%hity(sc%nhits) = to_int(t%s(3))
       end if
    end select
  end subroutine scene_line

  subroutine load_events(path, ev, nev)
    character(len=*), intent(in) :: path
    type(ev_t), intent(out) :: ev(:)
    integer, intent(out) :: nev
    integer :: u, ios
    character(len=MAXLINE) :: line
    type(tok_t) :: t
    nev = 0
    if (len_trim(path) == 0) return
    open(newunit=u, file=path, status='old', action='read', iostat=ios)
    if (ios /= 0) then
       write(0, '(A)') 'bwre: cannot open events: ' // trim(path)
       stop 2
    end if
    do
       read(u, '(A)', iostat=ios) line
       if (ios /= 0) exit
       line = adjustl(line)
       if (len_trim(line) == 0) cycle
       if (line(1:1) == '#') cycle
       call tokenize(line, t)
       if (t%n == 0) cycle
       if (nev >= size(ev)) exit
       nev = nev + 1
       ev(nev)%etype = t%s(1)
       ev(nev)%a = ''
       ev(nev)%b = ''
       ev(nev)%c = ''
       if (t%n >= 2) ev(nev)%a = t%s(2)
       if (t%n >= 3) ev(nev)%b = t%s(3)
       if (t%n >= 4) ev(nev)%c = t%s(4)
    end do
    close(u)
  end subroutine load_events

  ! ---------------------------------------------------------------- layout
  !
  ! Emission order is normative (SPEC section 4). Split ids are assigned in
  ! emission order (1,2,3...) independent of the dock depth, because the ratio
  ! override map is keyed by that id.
  subroutine layout_of(sc, L, ratios, use_ratios)
    type(scene_t), intent(in) :: sc
    type(lay_t), intent(inout) :: L
    integer, intent(in) :: ratios(MAXSPLIT)
    logical, intent(in) :: use_ratios
    integer :: W, H, dy, dh, tx, i, tw, ty, cx, cy, mh, mw
    integer :: th, tabh, ph, sh, spw, bw
    th = sc%th%titleH; tabh = sc%th%tabH; ph = sc%th%panelH
    sh = sc%th%statusH; spw = sc%th%splitW; bw = sc%th%btnW
    W = sc%w; H = sc%h
    L%nrect = 0
    L%nsplit = 0

    call push('frame', 'frame', 0, 0, W, H)
    call push('titlebar', 'titlebar', 0, 0, W, th)
    call push('button.min', 'button', W - 3 * bw, 0, bw, th)
    call push('button.max', 'button', W - 2 * bw, 0, bw, th)
    call push('button.close', 'button', W - bw, 0, bw, th)
    call push('tabstrip', 'tabstrip', 0, th, W, tabh)

    tx = 8
    do i = 1, sc%ntabs
       tw = max(120, min(220, 60 + 7 * uclen(sc%tabs(i))))
       if (tx + tw > W - 8) tw = max(0, W - 8 - tx)
       ty = th
       call push('tab.' // trim(itoa(i - 1)), 'tab', tx, ty, tw, tabh)
       cx = tx + tw - 24
       cy = ty + floordiv(tabh - 16, 2)
       call push('tabclose.' // trim(itoa(i - 1)), 'tabclose', cx, cy, 16, 16)
       tx = tx + tw + 2
    end do

    call push('statusbar', 'statusbar', 0, H - sh, W, sh)
    dy = th + tabh
    dh = H - dy - sh
    call push('docarea', 'docarea', 0, dy, W, dh)

    if (sc%root > 0) call walk(sc%root, 0, dy, W, dh)

    if (sc%menu_open /= 0) then
       mh = 32
       mw = 200
       call push('menu', 'menu', 8, th, mw, mh * sc%menu_n)
       do i = 1, sc%menu_n
          call push('menu.' // trim(itoa(i - 1)), 'menuitem', 8, th + (i - 1) * mh, mw, mh)
       end do
    end if

  contains

    subroutine push(id, role, x, y, w, h)
      character(len=*), intent(in) :: id, role
      integer, intent(in) :: x, y, w, h
      L%nrect = L%nrect + 1
      if (L%nrect > MAXRECT) then
         write(0, '(A)') 'bwre: too many rects'
         stop 4
      end if
      L%rects(L%nrect)%id = id
      L%rects(L%nrect)%role = role
      L%rects(L%nrect)%x = x
      L%rects(L%nrect)%y = y
      L%rects(L%nrect)%w = w
      L%rects(L%nrect)%h = h
    end subroutine push

    recursive subroutine walk(ni, rx, ry, rw, rh)
      integer, intent(in) :: ni, rx, ry, rw, rh
      integer :: avail, ratio, a, sid, lo, hi
      logical :: horiz
      if (sc%nodes(ni)%is_panel) then
         call push('panel.' // trim(sc%nodes(ni)%name), 'panel', rx, ry, rw, rh)
         call push('panelheader.' // trim(sc%nodes(ni)%name), 'panelheader', rx, ry, rw, ph)
         return
      end if
      horiz = sc%nodes(ni)%axis == 'h'
      if (horiz) then
         avail = rw - spw
      else
         avail = rh - spw
      end if
      sid = L%nsplit + 1
      ratio = sc%nodes(ni)%ratio
      if (use_ratios) ratio = ratios(sid)
      a = floordiv(avail * ratio + 500, 1000)
      lo = min(MIN_CHILD, avail)
      hi = avail - lo
      a = max(lo, min(hi, a))
      L%nsplit = L%nsplit + 1
      L%splits(sid)%id = itoa(sid)
      L%splits(sid)%axis = sc%nodes(ni)%axis
      L%splits(sid)%ratio = ratio
      L%splits(sid)%rx = rx
      L%splits(sid)%ry = ry
      L%splits(sid)%rw = rw
      L%splits(sid)%rh = rh
      L%splits(sid)%avail = avail
      if (horiz) then
         L%splits(sid)%sx = rx + a
         L%splits(sid)%sy = ry
         L%splits(sid)%sw = spw
         L%splits(sid)%sh = rh
         call walk(sc%nodes(ni)%child(1), rx, ry, a, rh)
         call push('splitter.' // trim(itoa(sid)), 'splitter', rx + a, ry, spw, rh)
         call walk(sc%nodes(ni)%child(2), rx + a + spw, ry, avail - a, rh)
      else
         L%splits(sid)%sx = rx
         L%splits(sid)%sy = ry + a
         L%splits(sid)%sw = rw
         L%splits(sid)%sh = spw
         call walk(sc%nodes(ni)%child(1), rx, ry, rw, a)
         call push('splitter.' // trim(itoa(sid)), 'splitter', rx, ry + a, rw, spw)
         call walk(sc%nodes(ni)%child(2), rx, ry + a + spw, rw, avail - a)
      end if
    end subroutine walk

  end subroutine layout_of

  ! Number of Unicode code points in a UTF-8 string: continuation bytes
  ! (0x80..0xBF) never start a code point. Tab width depends on this count.
  integer function uclen(s) result(n)
    character(len=*), intent(in) :: s
    integer :: i, c
    n = 0
    do i = 1, len_trim(s)
       c = iachar(s(i:i))
       if (c < 128 .or. c >= 192) n = n + 1
    end do
  end function uclen

  ! ---------------------------------------------------------------- hit test

  logical function inside_rect(r, x, y) result(v)
    type(rect_t), intent(in) :: r
    integer, intent(in) :: x, y
    v = x >= r%x .and. y >= r%y .and. x < r%x + r%w .and. y < r%y + r%h
  end function inside_rect

  integer function find_rect(L, id) result(ix)
    type(lay_t), intent(in) :: L
    character(len=*), intent(in) :: id
    integer :: i
    ix = 0
    do i = 1, L%nrect
       if (trim(L%rects(i)%id) == trim(id)) then
          ix = i
          return
       end if
    end do
  end function find_rect

  ! Priority is normative (SPEC section 5): menu overlay, resize border, window
  ! buttons, tabs, splitters, panel headers, tab strip, caption, status, client.
  function hit_test(sc, L, x, y, state, menu_open) result(tok)
    type(scene_t), intent(in) :: sc
    type(lay_t), intent(in) :: L
    integer, intent(in) :: x, y
    character(len=*), intent(in) :: state
    integer, intent(in) :: menu_open
    character(len=MAXLEN) :: tok
    integer :: i, ix
    tok = 'outside'
    if (menu_open /= 0) then
       ix = find_rect(L, 'menu')
       if (ix > 0) then
          if (inside_rect(L%rects(ix), x, y)) then
             do i = 1, sc%menu_n
                ix = find_rect(L, 'menu.' // trim(itoa(i - 1)))
                if (ix > 0) then
                   if (inside_rect(L%rects(ix), x, y)) then
                      tok = 'menu.' // trim(itoa(i - 1))
                      return
                   end if
                end if
             end do
             tok = 'menu'
             return
          end if
       end if
    end if
    if (trim(state) == 'normal') then
       if (x >= 0 .and. x < sc%w .and. y >= 0 .and. y < sc%h) then
          if (y < RESIZE .and. x < RESIZE) then
             tok = 'resize.nw'
             return
          else if (y < RESIZE .and. x >= sc%w - RESIZE) then
             tok = 'resize.ne'
             return
          else if (y >= sc%h - RESIZE .and. x < RESIZE) then
             tok = 'resize.sw'
             return
          else if (y >= sc%h - RESIZE .and. x >= sc%w - RESIZE) then
             tok = 'resize.se'
             return
          else if (y < RESIZE) then
             tok = 'resize.n'
             return
          else if (y >= sc%h - RESIZE) then
             tok = 'resize.s'
             return
          else if (x < RESIZE) then
             tok = 'resize.w'
             return
          else if (x >= sc%w - RESIZE) then
             tok = 'resize.e'
             return
          end if
       end if
    end if
    ix = find_rect(L, 'button.close')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'button.close'
          return
       end if
    end if
    ix = find_rect(L, 'button.max')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'button.max'
          return
       end if
    end if
    ix = find_rect(L, 'button.min')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'button.min'
          return
       end if
    end if
    do i = 1, sc%ntabs
       ix = find_rect(L, 'tabclose.' // trim(itoa(i - 1)))
       if (ix > 0) then
          if (inside_rect(L%rects(ix), x, y)) then
             tok = 'tabclose.' // trim(itoa(i - 1))
             return
          end if
       end if
       ix = find_rect(L, 'tab.' // trim(itoa(i - 1)))
       if (ix > 0) then
          if (inside_rect(L%rects(ix), x, y)) then
             tok = 'tab.' // trim(itoa(i - 1))
             return
          end if
       end if
    end do
    do i = 1, L%nsplit
       if (x >= L%splits(i)%sx .and. y >= L%splits(i)%sy .and. &
           x < L%splits(i)%sx + L%splits(i)%sw .and. &
           y < L%splits(i)%sy + L%splits(i)%sh) then
          tok = 'splitter.' // trim(itoa(i))
          return
       end if
    end do
    do i = 1, L%nrect
       if (trim(L%rects(i)%role) == 'panelheader') then
          if (inside_rect(L%rects(i), x, y)) then
             tok = 'panelheader.' // trim(L%rects(i)%id(13:))
             return
          end if
       end if
    end do
    ix = find_rect(L, 'tabstrip')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'tabstrip'
          return
       end if
    end if
    ix = find_rect(L, 'titlebar')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'caption'
          return
       end if
    end if
    ix = find_rect(L, 'statusbar')
    if (ix > 0) then
       if (inside_rect(L%rects(ix), x, y)) then
          tok = 'statusbar'
          return
       end if
    end if
    if (x >= 0 .and. y >= 0 .and. x < sc%w .and. y < sc%h) tok = 'client'
  end function hit_test

  ! ---------------------------------------------------------------- state machine

  subroutine run_engine(sc_in, ev, nev, lang, lines, nlines)
    type(scene_t), intent(in) :: sc_in
    type(ev_t), intent(in) :: ev(:)
    integer, intent(in) :: nev
    character(len=*), intent(in) :: lang
    character(len=MAXLINE), intent(out) :: lines(MAXLINES)
    integer, intent(out) :: nlines

    ! SAVE: the rect tables, op list and canonical buffer are far too large for
    ! a MinGW stack frame (STATUS_STACK_BUFFER_OVERRUN otherwise). Static storage
    ! keeps every frame small; the CLI is single-threaded so this is safe.
    type(scene_t), save :: sc
    type(lay_t), save :: L0, L, Lc
    integer, save :: ratios(MAXSPLIT)
    integer, save :: hx(MAXHIT), hy(MAXHIT)
    character(len=MAXLEN), save :: ht(MAXHIT)
    character(len=MAXLEN), save :: ops(MAXOP)
    integer :: nops, k, i, x, y, dx, dy, ix, pos, ratio
    character(len=MAXLEN) :: tok, drag_edge, drag_sid, hover
    logical :: hover_set, snapped
    integer :: drag_mode, lastx, lasty
    integer :: st_active, st_tab, st_menu
    character(len=MAXLEN) :: st_state
    character(len=MAXLINE) :: rat, piece, sline

    sc = sc_in
    nlines = 0
    nops = 0
    ratios = 0
    drag_mode = 0
    lastx = 0
    lasty = 0
    snapped = .false.
    hover_set = .false.
    hover = ''
    drag_edge = ''
    drag_sid = ''

    ! H lines are computed against the initial layout and the declared state.
    call layout_of(sc, L0, ratios, .false.)
    do i = 1, min(sc%nhits, MAXHIT)
       hx(i) = sc%hitx(i)
       hy(i) = sc%hity(i)
       ht(i) = hit_test(sc, L0, sc%hitx(i), sc%hity(i), sc%state, sc%menu_open)
    end do

    st_active = sc%active
    st_state = sc%state
    st_tab = sc%activeTab
    st_menu = sc%menu_open
    do i = 1, L0%nsplit
       ratios(i) = L0%splits(i)%ratio
    end do

    do k = 1, nev
       x = to_int(ev(k)%a)
       y = to_int(ev(k)%b)
       select case (trim(ev(k)%etype))
       case ('down')
          call layout_of(sc, Lc, ratios, .true.)
          tok = hit_test(sc, Lc, x, y, st_state, st_menu)
          if (st_active == 0) then
             st_active = 1
             call push_op('activate')
          end if
          if (st_menu /= 0 .and. tok(1:4) /= 'menu') then
             st_menu = 0
             call push_op('menu.close')
             call layout_of(sc, Lc, ratios, .true.)
             tok = hit_test(sc, Lc, x, y, st_state, st_menu)
          end if
          if (trim(tok) == 'caption' .or. trim(tok) == 'tabstrip') then
             drag_mode = 1
             lastx = x
             lasty = y
             snapped = .false.
             call push_op('drag.start move')
          else if (tok(1:7) == 'resize.') then
             drag_mode = 2
             drag_edge = tok(8:)
             lastx = x
             lasty = y
             call push_op('resize.start ' // trim(drag_edge))
          else if (trim(tok) == 'button.min') then
             st_state = 'minimized'
             call push_op('minimize')
          else if (trim(tok) == 'button.max') then
             if (trim(st_state) == 'maximized') then
                st_state = 'normal'
                call push_op('restore')
             else
                st_state = 'maximized'
                call push_op('maximize')
             end if
          else if (trim(tok) == 'button.close') then
             call push_op('close')
          else if (tok(1:9) == 'tabclose.') then
             i = to_int(tok(10:))
             call push_op('close-tab ' // trim(itoa(i)))
             call remove_tab(sc, i)
             st_tab = max(0, min(st_tab, sc%ntabs - 1))
             if (sc%ntabs == 0) call push_op('close')
          else if (tok(1:4) == 'tab.') then
             st_tab = to_int(tok(5:))
             call push_op('activate-tab ' // trim(itoa(st_tab)))
          else if (tok(1:9) == 'splitter.') then
             drag_mode = 3
             drag_sid = tok(10:)
             lastx = x
             lasty = y
             call push_op('splitter.start ' // trim(drag_sid))
          else if (tok(1:12) == 'panelheader.') then
             call push_op('panel.drag ' // trim(tok(13:)))
          else if (tok(1:5) == 'menu.') then
             call push_op('menu.command ' // trim(tok(6:)))
             st_menu = 0
          end if
       case ('move')
          if (drag_mode == 1) then
             dx = x - lastx
             dy = y - lasty
             lastx = x
             lasty = y
             call push_op('window.move ' // trim(itoa(dx)) // ' ' // trim(itoa(dy)))
             if (.not. snapped) then
                if (y <= 6) then
                   call push_op('snap.top')
                   snapped = .true.
                else if (x <= 6) then
                   call push_op('snap.left')
                   snapped = .true.
                else if (x >= sc%w - 6) then
                   call push_op('snap.right')
                   snapped = .true.
                end if
             end if
          else if (drag_mode == 2) then
             dx = x - lastx
             dy = y - lasty
             lastx = x
             lasty = y
             call push_op('resize ' // trim(drag_edge) // ' ' // trim(itoa(dx)) // ' ' // trim(itoa(dy)))
          else if (drag_mode == 3) then
             call layout_of(sc, Lc, ratios, .true.)
             ix = 0
             do i = 1, Lc%nsplit
                if (trim(Lc%splits(i)%id) == trim(drag_sid)) then
                   ix = i
                   exit
                end if
             end do
             if (ix > 0 .and. Lc%splits(ix)%avail /= 0) then
                if (Lc%splits(ix)%axis == 'h') then
                   pos = x - Lc%splits(ix)%rx
                else
                   pos = y - Lc%splits(ix)%ry
                end if
                ratio = floordiv(1000 * pos + floordiv(Lc%splits(ix)%avail, 2), Lc%splits(ix)%avail)
                ratio = max(200, min(800, ratio))
                ratios(ix) = ratio
                call push_op('splitter ' // trim(drag_sid) // ' ' // trim(itoa(ratio)))
             end if
          else
             call layout_of(sc, Lc, ratios, .true.)
             tok = hit_test(sc, Lc, x, y, st_state, st_menu)
             if (.not. hover_set .or. trim(tok) /= trim(hover)) then
                hover = tok
                hover_set = .true.
                call push_op('hover ' // trim(tok))
             end if
          end if
       case ('up')
          if (drag_mode /= 0) then
             select case (drag_mode)
             case (1)
                call push_op('drag.end')
             case (2)
                call push_op('resize.end')
             case (3)
                call push_op('splitter.end')
             end select
             drag_mode = 0
          end if
       case ('dbl')
          call layout_of(sc, Lc, ratios, .true.)
          tok = hit_test(sc, Lc, x, y, st_state, st_menu)
          if (trim(tok) == 'caption' .or. trim(tok) == 'tabstrip') then
             if (trim(st_state) == 'maximized') then
                st_state = 'normal'
                call push_op('restore')
             else
                st_state = 'maximized'
                call push_op('maximize')
             end if
          end if
       case ('key')
          if (trim(ev(k)%a) == 'Escape' .and. st_menu /= 0) then
             st_menu = 0
             call push_op('menu.close')
          else if (trim(ev(k)%a) == 'F11') then
             if (trim(st_state) == 'maximized') then
                st_state = 'normal'
                call push_op('restore')
             else
                st_state = 'maximized'
                call push_op('maximize')
             end if
          end if
       end select
    end do

    call layout_of(sc, L, ratios, .true.)

    ! Canonical order: language line, L*, H*, O*, S, END.
    lines(1) = 'BWRE/1 ' // trim(lang)
    nlines = 1
    do i = 1, L%nrect
       lines(nlines + 1) = 'L ' // trim(L%rects(i)%id) // ' ' // trim(L%rects(i)%role) // ' ' // &
            trim(itoa(L%rects(i)%x)) // ' ' // trim(itoa(L%rects(i)%y)) // ' ' // &
            trim(itoa(L%rects(i)%w)) // ' ' // trim(itoa(L%rects(i)%h))
       nlines = nlines + 1
    end do
    do i = 1, min(sc%nhits, MAXHIT)
       lines(nlines + 1) = 'H ' // trim(itoa(hx(i))) // ' ' // trim(itoa(hy(i))) // ' ' // trim(ht(i))
       nlines = nlines + 1
    end do
    do i = 1, nops
       lines(nlines + 1) = 'O ' // trim(ops(i))
       nlines = nlines + 1
    end do
    rat = '-'
    do i = 1, L%nsplit
       piece = trim(L%splits(i)%id) // ':' // trim(itoa(ratios(i)))
       if (i == 1) then
          rat = piece
       else
          rat = trim(rat) // ';' // trim(piece)
       end if
    end do
    sline = 'S active=' // trim(itoa(st_active)) // ' state=' // trim(st_state) // &
         ' tab=' // trim(itoa(st_tab)) // ' menu=' // trim(itoa(st_menu)) // &
         ' ratios=' // trim(rat)
    lines(nlines + 1) = sline
    nlines = nlines + 1
    lines(nlines + 1) = 'END'
    nlines = nlines + 1

  contains

    subroutine push_op(s)
      character(len=*), intent(in) :: s
      if (nops < MAXOP) then
         nops = nops + 1
         ops(nops) = s
      end if
    end subroutine push_op

  end subroutine run_engine

  subroutine remove_tab(sc, i0)
    type(scene_t), intent(inout) :: sc
    integer, intent(in) :: i0
    integer :: j
    if (i0 < 0 .or. i0 >= sc%ntabs) return
    do j = i0 + 1, sc%ntabs - 1
       sc%tabs(j) = sc%tabs(j + 1)
    end do
    if (sc%ntabs > 0) sc%tabs(sc%ntabs) = ''
    sc%ntabs = sc%ntabs - 1
  end subroutine remove_tab

  ! ---------------------------------------------------------------- CLI glue

  subroutine run_cli(scene_path, events_path, lang)
    character(len=*), intent(in) :: scene_path, events_path, lang
    type(scene_t), save :: sc
    type(ev_t), save :: ev(MAXOP)
    integer :: nev, nlines, i
    character(len=MAXLINE), save :: lines(MAXLINES)
    call load_scene(scene_path, sc)
    call load_events(events_path, ev, nev)
    call run_engine(sc, ev, nev, lang, lines, nlines)
    do i = 1, nlines
       write(*, '(A)') trim(lines(i))
    end do
  end subroutine run_cli

  function canonical(sc, ev, nev, lang) result(text)
    type(scene_t), intent(in) :: sc
    type(ev_t), intent(in) :: ev(:)
    integer, intent(in) :: nev
    character(len=*), intent(in) :: lang
    character(len=MAXLINE), save :: lines(MAXLINES)
    integer :: nlines, i
    character(len=:), allocatable :: text
    call run_engine(sc, ev, nev, lang, lines, nlines)
    text = ''
    do i = 1, nlines
       text = text // trim(lines(i)) // achar(10)
    end do
  end function canonical

end module bwre_engine
