      *> BWRE/1 engine -- COBOL port of spec/reference/engine.mjs
      *>
      *> GnuCOBOL 3 program (-free). Integer-only batch simulation:
      *> scene parse -> layout -> hit-test -> events -> canonical text.
      *> Dock tree walked with explicit frame stack (walk-node).
      *>
      *> Build: cobc -x -O0 -free -o /tmp/bwre_cobol bwre.cob atoi.cob permille.cob strlen.cob
      *> CLI:   bwre_cobol --scene <path> [--events <path>] --lang cobol
       identification division.
       program-id. bwre_cobol.
       environment division.
       input-output section.
       file-control.
           select sf-in assign to ws-fpath
               organization is line sequential.
       data division.
       file section.
       fd sf-in.
       01 sf-rec              pic x(4096).
       working-storage section.
01 cn-dash             pic x(1) value "-".
01 cn-colon            pic x(1) value ":".
01 cn-semicolon         pic x(1) value ";".
01 ws-num2s              pic x(8).
01 ws-arg4               pic x(8).
01 ev-i                 pic s9(9) value 0.
01 hit-i                pic s9(9) value 0.
01 ws-num-save          pic s9(9).
01 ws-seg-len2          pic s9(9) value 0.
01 ws-seg               pic x(256).
01 ws-seg-len           pic s9(9) value 0.
01 tmp-b2               pic 9.
01 tmp-rr               pic 9.
       01 tmp-rs1               pic 9 value 0.
       01 tmp-rs2               pic 9 value 0.
       01 tmp-rs3               pic 9 value 0.
       01 tmp-rs4               pic 9 value 0.
       01 tmp-rs5               pic 9 value 0.
       01 tmp-rs6               pic 9 value 0.
       01 tmp-rs7               pic 9 value 0.
       01 tmp-rs8               pic 9 value 0.
01 tmp-t                pic 9.
01 tmp-l                pic 9.
01 ws-h                 pic s9(9).
01 ws-w                 pic s9(9).
01 ws-y                 pic s9(9).
01 ws-x                 pic s9(9).
01 ob-len-hdr           pic s9(9).
01 ob-hdr               pic x(32).
01 ws-op-src             pic x(512).
01 tmp-off               pic s9(9).
       01 tmp-off2              pic s9(9).
01 tmp-node              pic s9(9).
       01 tmp-node0            pic s9(9) value 0.
01 ws-llens               pic s9(9) value 0.
01 ws-ppos               pic s9(9) value 0.
01 ws-sub-len2          pic s9(9) value 0.
01 ws-op-role           pic x(16).
01 ws-find-id           pic x(32).
01 ws-c                 pic x(1).
01 ws-d                 pic 9.
01 tmp-in               pic s9(9) value 0.
01 ws-len               pic s9(9) value 0.
01 ws-acc               pic x(32).
      *> ---- CLI / file state
       01 ws-cmdline          pic x(4096).
       01 ws-clen             pic s9(9) value 0.
       01 ws-cpos             pic s9(9) value 0.
       01 ws-argv             occurs 16 times.
           05 ws-argv-item    pic x(256).
       01 ws-argc             pic s9(9) value 0.
       01 ws-scenep           pic x(1024) value spaces.
       01 ws-eventsp          pic x(1024) value spaces.
       01 ws-evfile           pic 9 value 0.
       01 ws-fpath            pic x(1024).
       01 ws-eof              pic 9.
       01 ws-lang             pic x(16) value "reference".
      *> ---- text line buffer (one line at a time, CR-trimmed)
       01 ws-line             pic x(4096).
       01 ws-llen             pic s9(9) value 0.
       01 ws-lpos             pic s9(9) value 0.
       01 ws-lend             pic s9(9) value 0.
      *> ---- tokenizer table (per line)
       01 tt-count            pic s9(9) value 0.
       01 tt occurs 32 times.
           05 tt-item         pic x(4096).
           05 tt-len          pic s9(9) value 0.
      *> ---- theme (string fields; only the six metric keys are read)
       01 th-titleH           pic x(8) value "40".
       01 th-tabH             pic x(8) value "32".
       01 th-panelH           pic x(8) value "28".
       01 th-statusH          pic x(8) value "24".
       01 th-splitW           pic x(8) value "6".
       01 th-btnW             pic x(8) value "46".
      *> ---- scene fields
       01 sc-w                pic s9(9) value 800.
       01 sc-h                pic s9(9) value 600.
       01 sc-dpi              pic s9(9) value 1.
       01 sc-active           pic s9(9) value 1.
       01 sc-state            pic x(16) value "normal".
       01 sc-title            pic x(256) value "BWRE".
       01 sc-activeTab        pic s9(9) value 0.
       01 sc-menuOpen         pic s9(9) value 0.
      *> ---- tabs
       01 sc-tabCount         pic s9(9) value 0.
       01 sc-tabs occurs 32 times.
           05 sc-tabItem      pic x(256).
           05 sc-tabLen       pic s9(9) value 0.
      *> ---- menu items
       01 sc-menuCount        pic s9(9) value 0.
       01 sc-menuItems occurs 32 times.
           05 sc-menuItem     pic x(256).
      *> ---- scene hit points
       01 sc-hitCount         pic s9(9) value 0.
       01 sc-hits occurs 64 times.
           05 sc-hitX         pic s9(9).
           05 sc-hitY         pic s9(9).
      *> ---- dock node table (parent/sibling/child linked)
       01 dn-count            pic s9(9) value 0.
       01 dn-idx              pic 9(3).
       01 dn occurs 128 times.
           05 dn-kind         pic 9.          *> 1=split 2=panel
           05 dn-axis         pic x(1).       *> h/v for split
           05 dn-ratio        pic s9(9).      *> permille for split
           05 dn-name         pic x(64).      *> panel name
           05 dn-nameLen      pic s9(9) value 0.
           05 dn-parent       pic s9(9) value -1.
           05 dn-next         pic s9(9) value -1.
           05 dn-child        pic s9(9) value -1.
       01 dn-depth            occurs 64 times.
           05 dn-depthVal     pic s9(9).
       01 ds-node             occurs 64 times.
           05 dsn             pic s9(9).
      *> ---- events
       01 ev-count            pic s9(9) value 0.
       01 ev occurs 256 times.
           05 ev-type         pic x(8).
           05 ev-a            pic s9(9).
           05 ev-b            pic s9(9).
           05 ev-key          pic x(16).
      *> ---- layout results
       01 rc-count            pic s9(9) value 0.
       01 rc occurs 256 times.
           05 rc-id           pic x(32).
           05 rc-role         pic x(16).
           05 rc-x            pic s9(9).
           05 rc-y            pic s9(9).
           05 rc-w            pic s9(9).
           05 rc-h            pic s9(9).
      *> ---- splits (ordered by splitter id 1..n)
       01 sp-count            pic s9(9) value 0.
       01 sp occurs 64 times.
           05 sp-id           pic s9(9).
           05 sp-axis         pic x(1).
           05 sp-ratio        pic s9(9).
           05 sp-rectX        pic s9(9).
           05 sp-rectY        pic s9(9).
           05 sp-rectW        pic s9(9).
           05 sp-rectH        pic s9(9).
           05 sp-srX          pic s9(9).
           05 sp-srY          pic s9(9).
           05 sp-srW          pic s9(9).
           05 sp-srH          pic s9(9).
           05 sp-avail        pic s9(9).
      *> ---- splitter ratio overrides keyed by sid (index = sid)
       01 ro-valid            occurs 64 times.
           05 rov            pic 9.
       01 ro-ratio            occurs 64 times.
           05 rov-ratio      pic s9(9).
      *> ---- metrics (ints parsed from theme)
       01 mt-titleH           pic s9(9).
       01 mt-tabH             pic s9(9).
       01 mt-panelH           pic s9(9).
       01 mt-statusH          pic s9(9).
       01 mt-splitW           pic s9(9).
       01 mt-btnW             pic s9(9).
       01 ws-minchild         pic s9(9) value 120.
       01 ws-resize           pic s9(9) value 6.
      *> ---- walk stack (iterative dock walk; replaces recursion)
       01 wk-n                pic s9(9) value 0.
       01 wk-cont             occurs 64 times.
           05 wkc             pic 9.
       01 wk-sid              occurs 64 times.
           05 wks             pic s9(9).
       01 wk-split-pend       pic s9(9).
       01 wk-split-flag       pic 9.
       01 tmp-node2           pic s9(9).
       01 tmp-sid             pic s9(9).
       01 wk-node             occurs 64 times.
           05 wkn-node        pic s9(9).
       01 wk-x                occurs 64 times.
           05 wkn-x           pic s9(9).
       01 wk-y                occurs 64 times.
           05 wkn-y           pic s9(9).
       01 wk-w                occurs 64 times.
           05 wkn-w           pic s9(9).
       01 wk-h                occurs 64 times.
           05 wkn-h           pic s9(9).
      *> ---- run state
       01 st-active           pic s9(9).
       01 st-state            pic x(16).
       01 st-tab              pic s9(9).
       01 st-menu             pic s9(9).
      *> ---- drag state (mode: 0 none, 1 move, 2 resize, 3 splitter)
       01 dr-mode             pic s9(9) value 0.
       01 dr-edge             pic x(8).
       01 dr-sid              pic s9(9).
       01 dr-lastX            pic s9(9).
       01 dr-lastY            pic s9(9).
       01 dr-snapped          pic 9.
       01 hv-token            pic x(32) value spaces.
       01 hv-len              pic s9(9) value 0.
      *> ---- ops table
       01 op-count            pic s9(9) value 0.
       01 op occurs 512 times.
           05 op-text         pic x(64).
      *> ---- resolved hits (scene hits vs base layout)
       01 rh-x                occurs 64 times.
           05 rhx            pic s9(9).
       01 rh-y                occurs 64 times.
           05 rhy            pic s9(9).
       01 rh-token            occurs 64 times.
           05 rht            pic x(32).
      *> ---- hit-test scratch
       01 ht-token            pic x(32) value spaces.
       01 ht-len              pic s9(9) value 0.
       01 ht-state            pic x(16).
       01 ht-menu             pic s9(9).
       01 ts-x                pic s9(9).
       01 ts-y                pic s9(9).
       01 ts-kind             pic 9.
      *> ts-kind: 1 plain, 2 tab, 3 tabclose
       01 ts-idx              pic s9(9).
       01 ts-ratio            pic s9(9).
       01 ts-sid              pic s9(9).
01 tmp-i                 pic s9(9).
01 tmp-mi                 pic s9(9).
       01 tmp-ti               pic s9(9) value 0.
       01 it-i                pic s9(9).
       01 wd-node              pic s9(9) value 0.
       01 wd-0                   pic s9(9) value 0.
       01 wd-1                   pic s9(9) value 0.
       01 wd-2                   pic s9(9) value 0.
       01 wd-3                   pic s9(9) value 0.
       01 wd-0c                  pic s9(9) value 0.
       01 wd-1c                  pic s9(9) value 0.
       01 wd-2c                  pic s9(9) value 0.
       01 wd-3c                  pic s9(9) value 0.
       *> 迭代栈（unique 前缀 it-，避免与旧 wk-* 冲突）
        01 it-iter             pic s9(9) value 0.
       01 it-h                 pic s9(9) value 0.
       01 it-o                 pic s9(9) value 0.
       01 it-s                 pic s9(9) value 0.
        01 it occurs 128 times.
            05 it-node         pic s9(9).
            05 it-0            pic s9(9).
            05 it-1            pic s9(9).
            05 it-2            pic s9(9).
            05 it-3            pic s9(9).
            05 it-cont         pic 9.
            05 it-a            pic s9(9).
            05 it-av           pic s9(9).
       01 it-j                pic s9(9).
01 tmp-j                 pic s9(9).
       01 tmp-k               pic s9(9).
       01 tmp-n               pic s9(9).
       01 tmp-a               pic s9(9).
       01 tmp-b               pic s9(9).
       01 tmp-c               pic s9(9).
       01 tmp-d               pic s9(9).
       01 tmp-e               pic s9(9).
       01 tmp-r               pic s9(9).
       01 tmp-q               pic s9(9).
       01 tmp-v               pic s9(9) value 0.
       01 tmp-mn              pic s9(9) value 0.
       01 tmp-mx              pic s9(9) value 0.
       01 tmp-dy              pic s9(9).
       01 tmp-dh              pic s9(9).
       01 tmp-horiz           pic 9.
       01 tmp-pos             pic s9(9).
       01 tmp-cl              pic s9(9).
       01 tmp-wd              pic s9(9).
       01 tmp-len             pic s9(9).
       01 tmp-tw              pic s9(9).
       01 tmp-tx              pic s9(9).
       01 tmp-ty              pic s9(9).
       01 tmp-cx              pic s9(9).
       01 tmp-cy              pic s9(9).
       01 tmp-dx              pic s9(9).
       01 tmp-dy2             pic s9(9).
       01 tmp-avail           pic s9(9).
       01 tmp-half            pic s9(9).
       01 tmp-side            pic s9(9).
       01 tmp-rw              pic s9(9).
       01 tmp-rh              pic s9(9).
       01 tmp-lb              pic s9(9).
       01 tmp-p               pic s9(9).
       01 tmp-keepn           pic s9(9).
       01 ws-out              pic x(32).
       01 ws-ol               pic s9(9).
       01 ws-arg              pic x(1).
       01 ws-dig              pic 9.
       01 ws-neg              pic 9.
       01 cn-digits           pic x(10) value "0123456789".
       01 cn-lf               pic x(1) value x"0A".
       01 cn-sp               pic x(1) value " ".
      *> ---- final ratio map for the S line (keyed by sid)
       01 fr-valid            occurs 64 times.
           05 frv            pic 9.
       01 fr-ratio            occurs 64 times.
           05 fr-ratio-v     pic s9(9).
       01 fr-count            pic s9(9) value 0.
      *> ---- tab removal bookkeeping
       01 tb-keep occurs 32 times.
           05 tbk            pic 9.
      *> ---- string helpers (results in ws-token/ws-tlen, ws-sub-*)
       01 ws-token            pic x(4096).
       01 ws-tlen             pic s9(9) value 0.
       01 ws-sub-str          pic x(4096).
       01 ws-sub-len          pic s9(9) value 0.
       01 ws-app-str          pic x(4096).
       01 ws-app-len          pic s9(9) value 0.
      *> ---- output accumulation buffer (one line per record)
       01 ob-count            pic s9(9) value 0.
       01 ob-i                pic s9(9) value 1.
       01 ob occurs 4096 times.
           05 ob-text         pic x(256).
           05 ob-len           pic s9(9).
       procedure division.
       main-para.
           perform parse-argv
        if ws-scenep = spaces
               display "usage: bwre_cobol --scene P [--events P] --lang ID"
               move 1 to return-code
               stop run
           end-if
           perform read-scene-file
           if ws-evfile = 1
               perform read-events-file
           end-if
           perform run-engine
           perform emit-canonical
           stop run
           .
      *> ======================= CLI =======================
       parse-argv.
           accept ws-cmdline from command-line
           move 0 to ws-clen
           perform varying ws-cpos from 1 by 1 until ws-cpos > 4096
               move ws-cmdline(ws-cpos:1) to ws-arg
               if ws-arg not = space and ws-arg not = x"00"
                   move ws-cpos to ws-clen
               end-if
           end-perform
           move 0 to ws-argc
           move 1 to ws-cpos
           perform until ws-cpos > ws-clen
               perform skip-sp
               if ws-cpos > ws-clen
                   exit perform
               end-if
               move ws-cpos to tmp-i
               perform until ws-cpos > ws-clen
                   perform is-sp
                   if ws-arg = "1"
                       exit perform
                   end-if
                   add 1 to ws-cpos
               end-perform
               compute tmp-j = ws-cpos - tmp-i
               move ws-cmdline(tmp-i:tmp-j) to ws-argv-item(ws-argc + 1)
               add 1 to ws-argc
           end-perform
           move 1 to tmp-i
           perform until tmp-i > ws-argc
               evaluate function upper-case(function trim(ws-argv-item(tmp-i)))
                   when "--SCENE"
                       add 1 to tmp-i
                       move function trim(ws-argv-item(tmp-i)) to ws-scenep
                   when "--EVENTS"
                       add 1 to tmp-i
                       move function trim(ws-argv-item(tmp-i)) to ws-eventsp
                       move 1 to ws-evfile
                   when "--LANG"
                       add 1 to tmp-i
                       move function trim(ws-argv-item(tmp-i)) to ws-lang
               end-evaluate
               add 1 to tmp-i
           end-perform
           .
      *> ======================= file IO =======================
       read-scene-file.
           move ws-scenep to ws-fpath
           open input sf-in
           perform default-theme
           move 0 to dn-count
           move 0 to sc-tabCount
           move 0 to sc-menuCount
           move 0 to sc-hitCount
           move 0 to ws-eof
           move 0 to tmp-rr
           perform until ws-eof = 1
               read sf-in
                   at end
                       move 1 to ws-eof
                   not at end
                       move function trim(sf-rec) to ws-line
                       inspect ws-line replacing all x"0D" by spaces
                       perform trim-right-line
                       if ws-line not = spaces
                           perform parse-scene-line
                       end-if
               end-read
           end-perform
           close sf-in
           .
       read-events-file.
           move ws-eventsp to ws-fpath
           open input sf-in
           move 0 to ev-count
           move 0 to ws-eof
           perform until ws-eof = 1
               read sf-in
                   at end move 1 to ws-eof
                   not at end
                       move function trim(sf-rec) to ws-line
                       inspect ws-line replacing all x"0D" by spaces
                       perform trim-right-line
                       if ws-line not = spaces
                           perform parse-event-line
                       end-if
               end-read
           end-perform
           close sf-in
           .
      *> ======================= scene parse =======================
       parse-scene-line.
           perform tokenize-line
           if tt-count = 0
               exit paragraph
           end-if
           evaluate function upper-case(function trim(tt-item(1)))
               when "SCENE"
                   perform parse-scene-kw
               when "THEME"
                   perform parse-theme-kw
               when "DOCK"
                   perform parse-dock-kw
               when "TABS"
                   perform parse-tabs-kw
               when "ACTIVE"
                   perform atoi-tt2
                   move tmp-v to sc-activeTab
               when "MENU"
                   perform atoi-tt2
                   move tmp-v to sc-menuOpen
                   move 0 to sc-menuCount
                   perform varying tmp-i from 4 by 1 until tmp-i > tt-count
                       add 1 to sc-menuCount
                       move function trim(tt-item(tmp-i)) to sc-menuItem(sc-menuCount)
                   end-perform
               when "HITS"
                   move 0 to sc-hitCount
               when "HIT"
                   perform atoi-tt2
                   move tmp-v to sc-hitX(sc-hitCount + 1)
                   add 1 to sc-hitCount
                   perform atoi-tt3
                   move tmp-v to sc-hitY(sc-hitCount)
           end-evaluate
           .
       parse-scene-kw.
           call "atoi" using tt-item(3) tmp-v
           move tmp-v to sc-w
           call "atoi" using tt-item(4) tmp-v
           move tmp-v to sc-h
           call "atoi" using tt-item(5) tmp-v
           move tmp-v to sc-dpi
           move function trim(tt-item(6)) to sc-state
           call "atoi" using tt-item(7) tmp-v
           move tmp-v to sc-active
           if tt-count >= 8
               move function trim(tt-item(8)) to sc-title
           end-if
           .
       atoi-tt2.
           call "atoi" using tt-item(2) tmp-v
           .
       atoi-tt3.
           call "atoi" using tt-item(3) tmp-v
           .
       parse-theme-kw.
           perform varying tmp-i from 2 by 1 until tmp-i > tt-count
               move function trim(tt-item(tmp-i)) to ws-token
               move 0 to ws-tlen
               call "slentest" using ws-token tmp-v
               move tmp-v to ws-tlen
               perform split-kv
               if tmp-k > 0
                   evaluate function upper-case(ws-sub-str(1:tmp-k - 1))
                       when "TITLEH"
                           compute tmp-off = tmp-k + 1
                            move ws-sub-str(tmp-off:ws-sub-len2) to th-titleH
                       when "TABH"
                           compute tmp-off = tmp-k + 1
                            move ws-sub-str(tmp-off:ws-sub-len2) to th-tabH
                       when "PANELH"
                           compute tmp-off = tmp-k + 1
                            move ws-sub-str(tmp-off:ws-sub-len2) to th-panelH
                       when "STATUSH"
                           compute tmp-off = tmp-k + 1
                            move ws-sub-str(tmp-off:ws-sub-len2) to th-statusH
                       when "SPLITW"
                           compute tmp-off = tmp-k + 1
                            move ws-sub-str(tmp-off:ws-sub-len2) to th-splitW
                       when "BTNW"
                           compute tmp-off = tmp-k + 1
                           move ws-sub-str(tmp-off:ws-sub-len2) to th-btnW
                   end-evaluate
               end-if
           end-perform
           .
       parse-dock-kw.
       *> dock <depth> <panel|axis> [name|ratio] —— 镜像 engine.mjs:80-90
       *> 深度栈：dn-depthVal(depth+1)=node（depth 0..63 → idx 1..64），父=dn-depthVal(depth)
       *> 陷阱：occurs 下标用带符号 pic s9(9) 变量会读回垃圾（GnuCOBOL 此构建实证），
       *>       统一用无符号 dn-idx pic 9(3)。
            perform atoi-tt2
            move tmp-v to tmp-a                *> depth
            *> 深度回退：弹出比当前 depth 更深的栈帧（镜像 while stack.length > depth pop）
            *> stack[depth] 在 idx=depth+1，故清 idx >= depth+2
            compute dn-idx = tmp-a + 1
            perform varying dn-idx from dn-idx by 1 until dn-idx > 64
                move 0 to dn-depthVal(dn-idx)
            end-perform
            add 1 to dn-count
            move dn-count to tmp-b             *> new node index
            move -1 to dn-parent(tmp-b)
            move -1 to dn-next(tmp-b)
            move -1 to dn-child(tmp-b)
            move 0 to dn-nameLen(tmp-b)
            if function trim(tt-item(3)) = "panel"
                move 2 to dn-kind(tmp-b)
                move function trim(tt-item(4)) to dn-name(tmp-b)
                call "slentest" using dn-name(tmp-b) tmp-v
                move tmp-v to dn-nameLen(tmp-b)
            else
                move 1 to dn-kind(tmp-b)
                move function trim(tt-item(3)) to dn-axis(tmp-b)
                call "permille" using tt-item(4) tmp-v
                move tmp-v to dn-ratio(tmp-b)
            end-if
       *> 挂到父节点（depth>0 时父=stack[depth-1]=dn-depthVal(depth)）
            if tmp-a = 0
                move 1 to dn-idx
                move tmp-b to dsn(dn-idx)      *> 根
            else
                if tmp-a > 63
                    display "dock: bad parent depth " tmp-a
                    move 1 to return-code
                    stop run
                end-if
                move tmp-a to dn-idx           *> 父在 dn-depthVal(depth)
                move dn-depthVal(dn-idx) to tmp-c
                if tmp-c < 1 or dn-kind(tmp-c) not = 1
                    display "dock: bad parent depth " tmp-a
                    move 1 to return-code
                    stop run
                end-if
                move tmp-c to dn-parent(tmp-b)
                if dn-child(tmp-c) = -1
                    move tmp-b to dn-child(tmp-c)
                else
                    move dn-child(tmp-c) to tmp-e
                    perform until dn-next(tmp-e) = -1
                        move dn-next(tmp-e) to tmp-e
                    end-perform
                    move tmp-b to dn-next(tmp-e)
                end-if
            end-if
            compute dn-idx = tmp-a + 1
            move tmp-b to dn-depthVal(dn-idx)  *> stack[depth]=node
            .
       parse-tabs-kw.
           move 0 to sc-tabCount
           perform varying tmp-i from 3 by 1 until tmp-i > tt-count
               add 1 to sc-tabCount
               move function trim(tt-item(tmp-i)) to sc-tabItem(sc-tabCount)
               move 0 to tmp-n
               call "slentest" using sc-tabItem(sc-tabCount) tmp-v
               move tmp-v to sc-tabLen(sc-tabCount)
           end-perform
           .
       default-theme.
           move "40" to th-titleH
           move "32" to th-tabH
           move "28" to th-panelH
           move "24" to th-statusH
           move "6" to th-splitW
           move "46" to th-btnW
           .
      *> ======================= events parse =======================
       parse-event-line.
           perform tokenize-line
           if tt-count = 0
               exit paragraph
           end-if
           add 1 to ev-count
           move function trim(tt-item(1)) to ev-type(ev-count)
           move spaces to ev-key(ev-count)
           evaluate function upper-case(ev-type(ev-count))
               when "DOWN"
                   perform atoi-tt2
                   move tmp-v to ev-a(ev-count)
                   perform atoi-tt3
                   move tmp-v to ev-b(ev-count)
               when "MOVE"
                   perform atoi-tt2
                   move tmp-v to ev-a(ev-count)
                   perform atoi-tt3
                   move tmp-v to ev-b(ev-count)
               when "UP"
                   perform atoi-tt2
                   move tmp-v to ev-a(ev-count)
                   perform atoi-tt3
                   move tmp-v to ev-b(ev-count)
               when "DBL"
                   perform atoi-tt2
                   move tmp-v to ev-a(ev-count)
                   perform atoi-tt3
                   move tmp-v to ev-b(ev-count)
               when "KEY"
                   move function trim(tt-item(2)) to ev-key(ev-count)
           end-evaluate
           .

       *> ============== utility subprograms (in-file) ==============
       is-sp.
           move "0" to ws-arg
           move ws-cmdline(ws-cpos:1) to ws-arg
           if ws-arg = space
               move "1" to ws-arg
           end-if
           .
       skip-sp.
           perform until ws-cpos > ws-clen
               move ws-cmdline(ws-cpos:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               add 1 to ws-cpos
           end-perform
           .
       trim-right-line.
       *> 扫描 ws-line 1..4096 求最后非空格/非CR/非TAB位置（ws-llens 不可靠）
            move 0 to ws-llen
            perform varying ws-ppos from 1 by 1 until ws-ppos > 4096
                move ws-line(ws-ppos:1) to ws-arg
                if ws-arg not = space and ws-arg not = x"00" and ws-arg not = x"0D" and ws-arg not = x"09"
                    move ws-ppos to ws-llen
                end-if
            end-perform
            .
       split-kv.
       *> split ws-token at first "=" into key/value
       *> 结果：ws-sub-str 保留原串，tmp-k = "=" 位置（0 = 无）
       *> 用 ws-lpos 直接扫 ws-token，不用 strlen-on-token（其 tmp-i 会被后续覆盖）
            move ws-token to ws-sub-str
            move 0 to tmp-k
            move 0 to ws-sub-len2
            move 1 to ws-lpos
            perform until ws-lpos > 4096
                move ws-sub-str(ws-lpos:1) to ws-arg
                if ws-arg = space
                    exit perform
                end-if
                if tmp-k = 0
                    if ws-arg = "="
                        move ws-lpos to tmp-k
                    end-if
                end-if
                add 1 to ws-lpos
            end-perform
            if tmp-k > 0
                compute ws-sub-len2 = ws-lpos - tmp-k - 1
            end-if
            .
       strlen-on-token.
           move 0 to tmp-v
           move 1 to tmp-i
           perform until tmp-i > 4096
               move ws-token(tmp-i:1) to ws-arg
               if ws-arg = space
                   exit perform
               end-if
               add 1 to tmp-i
           end-perform
           compute tmp-v = tmp-i - 1
           .
       tokenize-line.
      *> 把 ws-line 拆成 tt-item(1..tt-count)/tt-len；双引号 token 支持 \ 转义
           move 0 to tt-count
           move 0 to ws-lpos
           compute ws-lpos = 1
           move ws-llen to ws-lend
           perform until ws-lpos > ws-lend
               move ws-line(ws-lpos:1) to ws-arg
               if ws-arg = space
                   add 1 to ws-lpos
               else
                   if ws-arg = x"22"
                      *> 双引号 token
                       add 1 to ws-lpos
                       add 1 to tt-count
                       move spaces to tt-item(tt-count)
                       move 0 to tmp-i
                       perform until ws-lpos > ws-lend
                           move ws-line(ws-lpos:1) to ws-arg
                           if ws-arg = x"22"
                               add 1 to ws-lpos
                               exit perform
                           end-if
                           if ws-arg = x"5C"
                              *> 转义：取下一字符
                               add 1 to ws-lpos
                               move ws-line(ws-lpos:1) to ws-arg
                           end-if
                           add 1 to tmp-i
                           move ws-arg to tt-item(tt-count)(tmp-i:1)
                           add 1 to ws-lpos
                       end-perform
                       move tmp-i to tt-len(tt-count)
                   else
                      *> 裸 token：读到空格为止
                       add 1 to tt-count
                       move spaces to tt-item(tt-count)
                       move 0 to tmp-i
                       perform until ws-lpos > ws-lend
                           move ws-line(ws-lpos:1) to ws-arg
                           if ws-arg = space
                               exit perform
                           end-if
                           add 1 to tmp-i
                           move ws-arg to tt-item(tt-count)(tmp-i:1)
                           add 1 to ws-lpos
                       end-perform
                       move tmp-i to tt-len(tt-count)
                   end-if
               end-if
           end-perform
           .

       *> ============== metrics + layout ==============
       compute-metrics.
           call "atoi" using th-titleH tmp-v
           move tmp-v to mt-titleH
           call "atoi" using th-tabH tmp-v
           move tmp-v to mt-tabH
           call "atoi" using th-panelH tmp-v
           move tmp-v to mt-panelH
           call "atoi" using th-statusH tmp-v
           move tmp-v to mt-statusH
           call "atoi" using th-splitW tmp-v
           move tmp-v to mt-splitW
           call "atoi" using th-btnW tmp-v
           move tmp-v to mt-btnW
           .
       push-rect.
      *> caller sets rc-id/rc-role/rc-x/y/w/h at rc-count+1 first
           add 1 to rc-count
           if rc-count > 256
               move 256 to rc-count
           end-if
           .
       itoa-num.
      *> tmp-a -> ws-out(1:ws-ol) decimal, mirrors num()
           move tmp-a to tmp-in
           move 0 to ws-ol
           move spaces to ws-out
           if tmp-a < 0
               move "-" to ws-out(1:1)
               move 1 to ws-ol
               compute tmp-a = -tmp-a
           end-if
           if tmp-a = 0
               move "0" to ws-out(1:1)
               move 1 to ws-ol
           end-if
           move spaces to ws-acc
           move 0 to ws-len
           perform until tmp-a = 0
               divide tmp-a by 10 giving tmp-q remainder ws-d
               compute tmp-off = ws-len + 1
                move ws-d to ws-acc(tmp-off:1)
               add 1 to ws-len
               compute tmp-a = tmp-q
           end-perform
           move 1 to it-i
           move ws-len to it-j
           perform until it-i > it-j
               move ws-acc(it-i:1) to ws-c
               move ws-acc(it-j:1) to ws-acc(it-i:1)
               move ws-c to ws-acc(it-j:1)
               add 1 to it-i
               subtract 1 from it-j
           end-perform
           compute tmp-off = 1 + ws-ol
            move ws-acc(1:ws-len) to ws-out(tmp-off:ws-len)
           add ws-len to ws-ol

           .
       push-nrect.
      *> ws-find-id/ws-op-role/ws-x/y/w/h -> "L id role x y w h" 入 ob-text
      *> 内联 trim（不依赖 trim-trail，避免共享变量冲突）
           move "L " to ws-app-str
           move 2 to ws-app-len
           move ws-find-id to ws-app-str(3:32)
      *> 内联 trim id：从位置 34 往前找最后非空格
           move 34 to tmp-i
           perform until tmp-i <= 2
               move ws-app-str(tmp-i:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           compute ws-app-len = tmp-i
      *> 空格分隔
           move cn-sp to ws-app-str(ws-app-len + 1:1)
           add 1 to ws-app-len
           move ws-op-role to ws-app-str(ws-app-len + 1:16)
      *> 内联 trim role：从 ws-app-len+16 往前找
           compute tmp-i = ws-app-len + 16
           perform until tmp-i <= ws-app-len
               move ws-app-str(tmp-i:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           compute ws-app-len = tmp-i
      *> role 后空格
           move cn-sp to ws-app-str(ws-app-len + 1:1)
           add 1 to ws-app-len
      *> x
           move ws-x to tmp-a
           perform itoa-num
           move ws-out(1:ws-ol) to ws-app-str(ws-app-len + 1:ws-ol)
           add ws-ol to ws-app-len
           move cn-sp to ws-app-str(ws-app-len + 1:1)
           add 1 to ws-app-len
      *> y
           move ws-y to tmp-a
           perform itoa-num
           move ws-out(1:ws-ol) to ws-app-str(ws-app-len + 1:ws-ol)
           add ws-ol to ws-app-len
           move cn-sp to ws-app-str(ws-app-len + 1:1)
           add 1 to ws-app-len
      *> w
           move ws-w to tmp-a
           perform itoa-num
           move ws-out(1:ws-ol) to ws-app-str(ws-app-len + 1:ws-ol)
           add ws-ol to ws-app-len
           move cn-sp to ws-app-str(ws-app-len + 1:1)
           add 1 to ws-app-len
      *> h
           move ws-h to tmp-a
           perform itoa-num
           move ws-out(1:ws-ol) to ws-app-str(ws-app-len + 1:ws-ol)
           add ws-ol to ws-app-len
      *> 同步写 rc 表（find-rect/inside-r 依赖）
           move ws-find-id to rc-id(rc-count + 1)
           move ws-op-role to rc-role(rc-count + 1)
           move ws-x to rc-x(rc-count + 1)
           move ws-y to rc-y(rc-count + 1)
           move ws-w to rc-w(rc-count + 1)
           move ws-h to rc-h(rc-count + 1)
               move ws-app-str(1:ws-app-len) to ob-text(ob-i)
           compute ob-len(ob-i) = ws-app-len
           add 1 to ob-i
           add 1 to rc-count
           if rc-count > 256
               move 256 to rc-count
           end-if
           .
       layout-engine.
            move 1 to ob-i
      *> 入口：清空并重建 rc-*/sp-*；ro-ratio 覆盖表在外部维护
       *> P6 layout entry
           perform compute-metrics
           move 0 to rc-count
           move 0 to sp-count
      *> frame
           move "frame" to ws-find-id
           move "frame" to ws-op-role
           move 0 to ws-x
           move 0 to ws-y
           move sc-w to ws-w
           move sc-h to ws-h
           perform push-nrect
      *> titlebar
           move "titlebar" to ws-find-id
           move "titlebar" to ws-op-role
           move 0 to ws-x
           move 0 to ws-y
           move sc-w to ws-w
           move mt-titleH to ws-h
           perform push-nrect
      *> buttons
           compute tmp-a = sc-w - 3 * mt-btnW
           move tmp-a to ws-x
           move "button.min" to ws-find-id
           move "button" to ws-op-role
           move 0 to ws-y
           move mt-btnW to ws-w
           move mt-titleH to ws-h
           perform push-nrect
           compute tmp-a = sc-w - 2 * mt-btnW
           move tmp-a to ws-x
           move "button.max" to ws-find-id
           perform push-nrect
           compute tmp-a = sc-w - mt-btnW
           move tmp-a to ws-x
           move "button.close" to ws-find-id
           perform push-nrect
      *> tabstrip
           move "tabstrip" to ws-find-id
           move "tabstrip" to ws-op-role
           move 0 to ws-x
           move mt-titleH to ws-y
           move sc-w to ws-w
           move mt-tabH to ws-h
           perform push-nrect
      *> tabs + tabclose
           move 8 to tmp-tx
           move 0 to tmp-ti
           perform until tmp-ti >= sc-tabCount
               add 1 to tmp-ti
               compute tmp-tw = 60 + 7 * sc-tabLen(tmp-ti)
               if tmp-tw < 120
                   move 120 to tmp-tw
               end-if
               if tmp-tw > 220
                   move 220 to tmp-tw
               end-if
               compute tmp-a = sc-w - 8 - tmp-tx
               if tmp-tx + tmp-tw > sc-w - 8
                   if tmp-a > 0
                       move tmp-a to tmp-tw
                   else
                       move 0 to tmp-tw
                   end-if
               end-if
               move mt-titleH to tmp-ty
               move "tab." to ws-app-str
               move 4 to ws-app-len
               compute tmp-a = tmp-ti - 1
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               compute ws-app-len = ws-app-len + ws-ol
               move ws-app-str(1:ws-app-len) to ws-find-id
               move "tab" to ws-op-role
               move tmp-tx to ws-x
               move tmp-ty to ws-y
               move tmp-tw to ws-w
               move mt-tabH to ws-h
               perform push-nrect
               move "tabclose." to ws-app-str
               move 9 to ws-app-len
               compute tmp-a = tmp-ti - 1
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               compute ws-app-len = ws-app-len + ws-ol
               move ws-app-str(1:ws-app-len) to ws-find-id
               move "tabclose" to ws-op-role
               compute tmp-cx = tmp-tx + tmp-tw - 24
               compute tmp-cy = tmp-ty + (mt-tabH - 16) / 2
               move tmp-cx to ws-x
               move tmp-cy to ws-y
               move 16 to ws-w
               move 16 to ws-h
               perform push-nrect
               add tmp-tw to tmp-tx
               add 2 to tmp-tx
           end-perform
      *> statusbar
           move "statusbar" to ws-find-id
           move "statusbar" to ws-op-role
           move 0 to ws-x
           compute tmp-a = sc-h - mt-statusH
           move tmp-a to ws-y
           move sc-w to ws-w
           move mt-statusH to ws-h
           perform push-nrect
      *> docarea
           move "docarea" to ws-find-id
           move "docarea" to ws-op-role
           move 0 to ws-x
           compute tmp-dy = mt-titleH + mt-tabH
           move tmp-dy to ws-y
           move sc-w to ws-w
           compute tmp-dh = sc-h - tmp-dy - mt-statusH
           move tmp-dh to ws-h
           perform push-nrect
           .
       *> dock walk（单步续走栈：wk-cont 0=进入,1=child0后push splitter再child1,2=完成弹出）
       *> dock walk：调 dock-walk 段落
            perform dock-walk
           perform menu-layout
            .
       dock-walk.
           add 1 to tmp-b2
           if dn-count = 0
               exit paragraph
           end-if
       *> 初始化栈：根节点 = dsn(1)，rect = docarea
           move 1 to it-iter
           move dsn(1) to it-node(1)
           move 0 to it-0(1)
           move tmp-dy to it-1(1)
           move sc-w to it-2(1)
           move tmp-dh to it-3(1)
           move 0 to it-cont(1)
           perform wt-loop
           .
       walk-tree.
       *> 显式栈迭代版 dock walk（镜像 engine.mjs:160-179 walk(node,rect)）
       *> wk-cont: 0=进入节点 1=child0已走完待push splitter+child1 2=完成
       *> 栈帧 1..it-iter：wk-node/wk-0..3=rect，wk-a/wk-av=split 计算结果
   wt-loop.
           if it-iter < 1
               exit paragraph
           end-if
           if it-cont(it-iter) not = 0
               go to wt-resume
           end-if
       *> ---- wk-cont=0：进入节点
           move it-node(it-iter) to tmp-node
           if dn-kind(tmp-node) = 2
       *> panel：push panel.NAME + panelheader.NAME，弹帧
               move "panel." to ws-app-str
               move 6 to ws-app-len
               compute tmp-off = ws-app-len + 1
               move dn-name(tmp-node) to ws-app-str(tmp-off:dn-nameLen(tmp-node))
               compute ws-app-len = ws-app-len + dn-nameLen(tmp-node)
               move ws-app-str(1:ws-app-len) to ws-find-id
               move "panel" to ws-op-role
               move it-0(it-iter) to ws-x
               move it-1(it-iter) to ws-y
               move it-2(it-iter) to ws-w
               move it-3(it-iter) to ws-h
               perform push-nrect
               move "panelheader." to ws-app-str
               move 12 to ws-app-len
               compute tmp-off = ws-app-len + 1
               move dn-name(tmp-node) to ws-app-str(tmp-off:dn-nameLen(tmp-node))
               compute ws-app-len = ws-app-len + dn-nameLen(tmp-node)
               move ws-app-str(1:ws-app-len) to ws-find-id
               move "panelheader" to ws-op-role
               move it-0(it-iter) to ws-x
               move it-1(it-iter) to ws-y
               move it-2(it-iter) to ws-w
               move mt-panelH to ws-h
               perform push-nrect
               subtract 1 from it-iter
               go to wt-loop
           end-if
       *> split：算 avail/ratio/clamp/a（结果存本帧 wk-a/wk-av）
           move 0 to tmp-horiz
           if dn-axis(tmp-node) = "h"
               move 1 to tmp-horiz
               compute tmp-avail = it-2(it-iter) - mt-splitW
           else
               compute tmp-avail = it-3(it-iter) - mt-splitW
           end-if
           move dn-ratio(tmp-node) to tmp-r
           if rov(sp-count + 1) = 1
               move rov-ratio(sp-count + 1) to tmp-r
           end-if
           compute tmp-a = (tmp-avail * tmp-r + 500) / 1000
           compute tmp-mn = ws-minchild
           if tmp-mn > tmp-avail
               move tmp-avail to tmp-mn
           end-if
           compute tmp-mx = tmp-avail - tmp-mn
           if tmp-a < tmp-mn
               move tmp-mn to tmp-a
           end-if
           if tmp-a > tmp-mx
               move tmp-mx to tmp-a
           end-if
           move tmp-a to it-a(it-iter)
           move tmp-avail to it-av(it-iter)
       *> 建 sp 表项与 sRect
           add 1 to sp-count
           move sp-count to sp-id(sp-count)
           move dn-axis(tmp-node) to sp-axis(sp-count)
           move tmp-r to sp-ratio(sp-count)
           move it-0(it-iter) to sp-rectX(sp-count)
           move it-1(it-iter) to sp-rectY(sp-count)
           move it-2(it-iter) to sp-rectW(sp-count)
           move it-3(it-iter) to sp-rectH(sp-count)
           move tmp-avail to sp-avail(sp-count)
           if tmp-horiz = 1
               move it-0(it-iter) to sp-srX(sp-count)
               move it-1(it-iter) to sp-srY(sp-count)
               compute sp-srX(sp-count) = it-0(it-iter) + tmp-a
               move it-3(it-iter) to sp-srH(sp-count)
               move mt-splitW to sp-srW(sp-count)
           else
               move it-0(it-iter) to sp-srX(sp-count)
               compute sp-srY(sp-count) = it-1(it-iter) + tmp-a
               move it-2(it-iter) to sp-srW(sp-count)
               move mt-splitW to sp-srH(sp-count)
           end-if
       *> 压入 child0 帧；本帧置 wk-cont=1
           move dn-child(tmp-node) to tmp-node2
           if tmp-node2 > 0
               add 1 to it-iter
               move tmp-node2 to it-node(it-iter)
               move 0 to it-cont(it-iter)
               if tmp-horiz = 1
                   move it-0(it-iter - 1) to it-0(it-iter)
                   move it-1(it-iter - 1) to it-1(it-iter)
                   move it-a(it-iter - 1) to it-2(it-iter)
                   move it-3(it-iter - 1) to it-3(it-iter)
               else
                   move it-0(it-iter - 1) to it-0(it-iter)
                   move it-1(it-iter - 1) to it-1(it-iter)
                   move it-2(it-iter - 1) to it-2(it-iter)
                   move it-a(it-iter - 1) to it-3(it-iter)
               end-if
               move 1 to it-cont(it-iter - 1)
               go to wt-loop
           end-if
       *> 无 child0：push splitter 后处理 child1（wt-child1 负责压帧或置2）
           move sp-count to tmp-sid
           perform push-splitter-by-id
           perform wt-child1
           go to wt-loop
           .
       *> ---- wk-cont=1/2：子帧完成，恢复
   wt-resume.
           if it-cont(it-iter) = 1
               move sp-count to tmp-sid
               perform push-splitter-by-id
               perform wt-child1
               go to wt-loop
           end-if
           subtract 1 from it-iter
           go to wt-loop.
       *> ---- 子例程：push splitter（tmp-sid 项的 sRect）
       push-splitter-by-id.
           move "splitter." to ws-app-str
           move 9 to ws-app-len
           move tmp-sid to tmp-a
           perform itoa-num
           compute tmp-off = ws-app-len + 1
           move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
           compute ws-app-len = ws-app-len + ws-ol
           move ws-app-str(1:ws-app-len) to ws-find-id
           move "splitter" to ws-op-role
           move sp-srX(tmp-sid) to ws-x
           move sp-srY(tmp-sid) to ws-y
           move sp-srW(tmp-sid) to ws-w
           move sp-srH(tmp-sid) to ws-h
           perform push-nrect
           .
       *> ---- 子例程：child1 压帧（bRect）；无 child1 则置本帧 wk-cont=2
       wt-child1.
           move it-node(it-iter) to tmp-node
           move dn-child(tmp-node) to tmp-node0
           move dn-next(tmp-node0) to tmp-node2
           if tmp-node2 > 0
               add 1 to it-iter
               move tmp-node2 to it-node(it-iter)
               move 0 to it-cont(it-iter)
               if dn-axis(tmp-node) = "h"
                   compute it-0(it-iter) = it-0(it-iter - 1) + it-a(it-iter - 1) + mt-splitW
                   move it-1(it-iter - 1) to it-1(it-iter)
                   compute it-2(it-iter) = it-av(it-iter - 1) - it-a(it-iter - 1)
                   move it-3(it-iter - 1) to it-3(it-iter)
               else
                   move it-0(it-iter - 1) to it-0(it-iter)
                   compute it-1(it-iter) = it-1(it-iter - 1) + it-a(it-iter - 1) + mt-splitW
                   move it-2(it-iter - 1) to it-2(it-iter)
                   compute it-3(it-iter) = it-av(it-iter - 1) - it-a(it-iter - 1)
               end-if
               move 2 to it-cont(it-iter - 1)
           else
               move 2 to it-cont(it-iter)
           end-if
           .
       *> ======================= hit-test =======================
       menu-layout.
      *> menu 布局（镜像 engine.mjs:182-186）：sc-menuOpen=1 时输出 menu + menu.N
            if sc-menuOpen not = 1
                exit paragraph
            end-if
            move "menu" to ws-find-id
            move "menu" to ws-op-role
            move 8 to ws-x
            move mt-titleH to ws-y
            move 200 to ws-w
            compute tmp-a = 32 * sc-menuCount
            move tmp-a to ws-h
            perform push-nrect
            move 0 to tmp-j
            perform until tmp-j >= sc-menuCount
                add 1 to tmp-j
                move "menu." to ws-app-str
                move 5 to ws-app-len
                compute tmp-a = tmp-j - 1
                perform itoa-num
                compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
                compute ws-app-len = ws-app-len + ws-ol
                move ws-app-str(1:ws-app-len) to ws-find-id
                move "menuitem" to ws-op-role
                move 8 to ws-x
                compute ws-y = mt-titleH + (tmp-j - 1) * 32
                move 200 to ws-w
                move 32 to ws-h
                perform push-nrect
            end-perform
            .
       find-rect.
      *> ws-find-id -> tmp-r = rect 下标（0 = 未找到）；tmp-l = 1 表示找到
           move 0 to tmp-r
           move 0 to tmp-l
           move 1 to tmp-i
           perform until tmp-i > rc-count
               if rc-id(tmp-i) = ws-find-id
                   move tmp-i to tmp-r
                   move 1 to tmp-l
                   exit perform
               end-if
               add 1 to tmp-i
           end-perform
           .
       inside-r.
      *> tmp-r = rect 下标，ts-x/ts-y -> tmp-l(1=inside)
           move 0 to tmp-l
           if ts-x >= rc-x(tmp-r)
               if ts-y >= rc-y(tmp-r)
                   compute tmp-a = rc-x(tmp-r) + rc-w(tmp-r)
                   if ts-x < tmp-a
                       compute tmp-a = rc-y(tmp-r) + rc-h(tmp-r)
                       if ts-y < tmp-a
                           move 1 to tmp-l
                       end-if
                   end-if
               end-if
           end-if
           .
       hit-test.
      *> 输入：ts-x/ts-y + ht-state/ht-menu；输出：ht-token/ht-len
      *> 优先级：menu > resize > buttons > tabs > splitter > panelheader >
      *>         tabstrip > caption > statusbar > client > outside
           if ht-menu = 1
               move "menu" to ws-find-id
               perform find-rect
               if tmp-l = 1
                   perform inside-r
                   if tmp-l = 1
                      *> 在菜单框内：逐项找
                       move 0 to tmp-mi
                       perform until tmp-mi >= sc-menuCount
                           add 1 to tmp-mi
                           move "menu." to ws-app-str
                           move 5 to ws-app-len
                           compute tmp-a = tmp-mi - 1
                           perform itoa-num
                           compute tmp-off = ws-app-len + 1
                           move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
                           compute ws-app-len = ws-app-len + ws-ol
                           move ws-app-str(1:ws-app-len) to ws-find-id
                           perform find-rect
                           if tmp-l = 1
                               perform inside-r
                               if tmp-l = 1
                                   move ws-find-id to ht-token
                                   move ws-app-len to ht-len
                                   exit paragraph
                               end-if
                           end-if
                       end-perform
                      *> 在菜单框但不在任何项上
                       move "menu" to ht-token
                       move 4 to ht-len
                       exit paragraph
                   end-if
               end-if
           end-if
      *> resize 边框（仅 normal 状态）
       *> resize 边框（仅 normal 状态；局部变量 tmp-rs1..rs8，防 tmp-l 被复用）
           if ht-state = "normal"
               if ts-x >= 0
                   if ts-y >= 0
                       if ts-x < sc-w
                           if ts-y < sc-h
                               move 0 to tmp-rs5
                               if ts-x < ws-resize
                                   move 1 to tmp-rs5
                               end-if
                               move 0 to tmp-rs6
                               compute tmp-r = sc-w - ws-resize
                               if ts-x >= tmp-r
                                   move 1 to tmp-rs6
                               end-if
                               move 0 to tmp-rs7
                               compute tmp-r = sc-h - ws-resize
                               if ts-y >= tmp-r
                                   move 1 to tmp-rs7
                               end-if
                               move 0 to tmp-rs8
                               if ts-y < ws-resize
                                   move 1 to tmp-rs8
                               end-if
                               if tmp-rs5 = 1 and tmp-rs8 = 1
                                   move "resize.nw" to ht-token
                                   move 9 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs6 = 1 and tmp-rs8 = 1
                                   move "resize.ne" to ht-token
                                   move 9 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs5 = 1 and tmp-rs7 = 1
                                   move "resize.sw" to ht-token
                                   move 9 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs6 = 1 and tmp-rs7 = 1
                                   move "resize.se" to ht-token
                                   move 9 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs8 = 1
                                   move "resize.n" to ht-token
                                   move 8 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs7 = 1
                                   move "resize.s" to ht-token
                                   move 8 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs5 = 1
                                   move "resize.w" to ht-token
                                   move 8 to ht-len
                                   exit paragraph
                               end-if
                               if tmp-rs6 = 1
                                   move "resize.e" to ht-token
                                   move 8 to ht-len
                                   exit paragraph
                               end-if
                           end-if
                       end-if
                   end-if
               end-if
           end-if
      *> buttons（close/max/min 顺序）
           move "button.close" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "button.close" to ht-token
                   move 12 to ht-len
                   exit paragraph
               end-if
           end-if
           move "button.max" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "button.max" to ht-token
                   move 10 to ht-len
                   exit paragraph
               end-if
           end-if
           move "button.min" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "button.min" to ht-token
                   move 10 to ht-len
                   exit paragraph
               end-if
           end-if
      *> tabs：tabclose.i 先于 tab.i
           move 0 to tmp-ti
           perform until tmp-ti >= sc-tabCount
               add 1 to tmp-ti
               move "tabclose." to ws-app-str
               move 9 to ws-app-len
               compute tmp-a = tmp-ti - 1
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               compute ws-app-len = ws-app-len + ws-ol
               move ws-app-str(1:ws-app-len) to ws-find-id
               perform find-rect
               if tmp-l = 1
                   perform inside-r
                   if tmp-l = 1
                       move ws-app-str(1:ws-app-len) to ht-token
                       move ws-app-len to ht-len
                       exit paragraph
                   end-if
               end-if
               move "tab." to ws-app-str
               move 4 to ws-app-len
               compute tmp-a = tmp-ti - 1
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               compute ws-app-len = ws-app-len + ws-ol
               move ws-app-str(1:ws-app-len) to ws-find-id
               perform find-rect
               if tmp-l = 1
                   perform inside-r
                   if tmp-l = 1
                       move ws-app-str(1:ws-app-len) to ht-token
                       move ws-app-len to ht-len
                       exit paragraph
                   end-if
               end-if
           end-perform
      *> splitter（按 sp 表顺序）
           move 1 to tmp-i
           perform until tmp-i > sp-count
               if ts-x >= sp-srX(tmp-i)
                   if ts-y >= sp-srY(tmp-i)
                       compute tmp-a = sp-srX(tmp-i) + sp-srW(tmp-i)
                       if ts-x < tmp-a
                           compute tmp-a = sp-srY(tmp-i) + sp-srH(tmp-i)
                           if ts-y < tmp-a
                               move "splitter." to ws-app-str
                               move 9 to ws-app-len
                               move tmp-i to tmp-a
                               perform itoa-num
                               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
                               compute ws-app-len = ws-app-len + ws-ol
                               move ws-app-str(1:ws-app-len) to ht-token
                               move ws-app-len to ht-len
                               exit paragraph
                           end-if
                       end-if
                   end-if
               end-if
               add 1 to tmp-i
           end-perform
      *> panelheader（role 扫描）
           move 1 to tmp-i
           perform until tmp-i > rc-count
               if rc-role(tmp-i) = "panelheader"
                   move tmp-i to tmp-r
                   perform inside-r
                   if tmp-l = 1
                      *> panelheader.NAME -> NAME 从 id 第 13 位起
                       move rc-id(tmp-i)(13:) to ws-app-str
                       compute ws-app-len = 32 - 12
                      *> 去尾部空格
                       perform until ws-app-len > 0
                           move ws-app-str(tmp-off:1) to ws-arg
                           if ws-arg not = space
                               exit perform
                           end-if
                           subtract 1 from ws-app-len
                       end-perform
                       move "panelheader." to ht-token
                       move 12 to ht-len
                       compute tmp-off = ht-len + 1
            move ws-app-str(1:ws-app-len) to ht-token(tmp-off:ws-app-len)
                       add ws-app-len to ht-len
                       exit paragraph
                   end-if
               end-if
               add 1 to tmp-i
           end-perform
      *> tabstrip
           move "tabstrip" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "tabstrip" to ht-token
                   move 8 to ht-len
                   exit paragraph
               end-if
           end-if
      *> caption（titlebar）
           move "titlebar" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "caption" to ht-token
                   move 7 to ht-len
                   exit paragraph
               end-if
           end-if
      *> statusbar
           move "statusbar" to ws-find-id
           perform find-rect
           if tmp-l = 1
               perform inside-r
               if tmp-l = 1
                   move "statusbar" to ht-token
                   move 9 to ht-len
                   exit paragraph
               end-if
           end-if
      *> client / outside
           if ts-x >= 0
               if ts-y >= 0
                   if ts-x < sc-w
                       if ts-y < sc-h
                           move "client" to ht-token
                           move 6 to ht-len
                           exit paragraph
                       end-if
                   end-if
               end-if
           end-if
           move "outside" to ht-token
           move 7 to ht-len
           .
       *> ======================= run 状态机 =======================
       push-op.
      *> ws-op-src(1:ws-app-len) = 完整 op（前缀+append 累积）
           move ws-op-src(1:ws-app-len) to op-text(op-count + 1)
           add 1 to op-count
           if op-count > 512
               move 512 to op-count
           end-if
           .
       op-join.
      *> ws-op-src 已含第一段；追加 ws-seg(1:ws-seg-len) 与 tmp-a 数字
           if ws-seg-len > 0
               compute tmp-off = ws-app-len + 1
                move ws-seg(1:ws-seg-len) to ws-op-src(tmp-off:ws-seg-len)
               compute ws-seg-len2 = ws-app-len + ws-seg-len
           else
               move ws-app-len to ws-seg-len2
           end-if
                               move 0 to tmp-rs8
                               if ts-y < ws-resize
                                   move 1 to tmp-rs8
                               end-if
           move ws-seg-len2 to ws-app-len
           move tmp-a to ws-num-save
           perform itoa-num
           compute tmp-off = ws-app-len + 1
            move ws-out(1:ws-ol) to ws-op-src(tmp-off:ws-ol)
           compute ws-app-len = ws-app-len + ws-ol
           move ws-num-save to tmp-a
           .
       run-engine.
      *> L0：基础布局 + 场景命中点解析（hits）
           perform layout-engine
           move 0 to hit-i
           perform until hit-i >= sc-hitCount
               add 1 to hit-i
               move sc-hitX(hit-i) to ts-x
               move sc-hitY(hit-i) to ts-y
               move sc-state to ht-state
               move sc-menuOpen to ht-menu
               perform hit-test
               move sc-hitX(hit-i) to rhx(hit-i)
               move sc-hitY(hit-i) to rhy(hit-i)
               move ht-token(1:ht-len) to rht(hit-i)
           end-perform
      *> 运行态初始化
           move sc-active to st-active
           move sc-state to st-state
           move sc-activeTab to st-tab
           move sc-menuOpen to st-menu
           move 0 to dr-mode
           move spaces to hv-token
           move 0 to hv-len
           move 0 to op-count
           move 0 to fr-count
      *> ratio 覆盖表：从基础布局的 sp 表灌入
           move 1 to tmp-i
           perform until tmp-i > sp-count
               move 1 to rov(tmp-i)
               move sp-ratio(tmp-i) to rov-ratio(tmp-i)
               move 1 to frv(tmp-i)
               move sp-ratio(tmp-i) to fr-ratio-v(tmp-i)
               add 1 to fr-count
               add 1 to tmp-i
           end-perform
      *> 事件循环
           move 0 to ev-i
           perform until ev-i >= ev-count
               add 1 to ev-i
               move ev-a(ev-i) to ts-x
               move ev-b(ev-i) to ts-y
               evaluate function upper-case(ev-type(ev-i))
                   when "DOWN"
                       perform hit-current
                       if st-active = 0
                           move 1 to st-active
                           move "activate" to ws-op-src
                           move 8 to ws-seg-len
                           move 8 to ws-app-len
                           perform push-op
                       end-if
                       if st-menu = 1
                           move ht-token(1:4) to ws-arg4
                           if ws-arg4 not = "menu"
                               move 0 to st-menu
                               move "menu.close" to ws-op-src
                               move 10 to ws-seg-len
                               move 10 to ws-app-len
                               perform push-op
                               perform hit-current
                           end-if
                       end-if
                       perform down-dispatch
                   when "MOVE"
                       perform move-dispatch
                   when "UP"
                       if dr-mode > 0
                           perform up-dispatch
                       end-if
                   when "DBL"
                       perform hit-current
                       if ht-token(1:7) = "caption"
                           perform dbl-toggle
                       end-if
                       if ht-token(1:8) = "tabstrip"
                           perform dbl-toggle
                       end-if
                   when "KEY"
                       if ev-key(ev-i) = "Escape"
                           if st-menu = 1
                               move 0 to st-menu
                               move "menu.close" to ws-op-src
                               move 10 to ws-seg-len
                               move 10 to ws-app-len
                               perform push-op
                           end-if
                       end-if
                       if ev-key(ev-i) = "F11"
                           perform dbl-toggle
                       end-if
               end-evaluate
           end-perform
           .
       hit-current.
      *> 用当前 st-state/st-menu 重算 ts-x/ts-y 的 hit
           move st-state to ht-state
           move st-menu to ht-menu
           perform hit-test
           .
       dbl-toggle.
           if st-state = "maximized"
               move "normal" to st-state
               move "restore" to ws-op-src
               move 7 to ws-seg-len
               move 7 to ws-app-len
           else
               move "maximized" to st-state
               move "maximize" to ws-op-src
               move 8 to ws-seg-len
               move 8 to ws-app-len
           end-if
           perform push-op
           .
       down-dispatch.
           evaluate TRUE
               when ht-token(1:7) = "caption"
                   perform start-drag-move
               when ht-token(1:8) = "tabstrip"
                   perform start-drag-move
               when ht-token(1:7) = "resize."
                   move ht-token(8:8) to dr-edge
                   move 2 to dr-mode
                   move ts-x to dr-lastX
                   move ts-y to dr-lastY
                   move "resize.start " to ws-op-src
                   move 13 to ws-seg-len
                   move 13 to ws-app-len
                   move dr-edge to ws-seg(1:8)
                   move 8 to tmp-i
                   perform append-edge
                   perform push-op
               when ht-token(1:10) = "button.min"
                   move "minimized" to st-state
                   move "minimize" to ws-op-src
                   move 8 to ws-seg-len
                   move 8 to ws-app-len
                   perform push-op
               when ht-token(1:10) = "button.max"
                   if st-state = "maximized"
                       move "normal" to st-state
                       move "restore" to ws-op-src
                       move 7 to ws-seg-len
                       move 7 to ws-app-len
                   else
                       move "maximized" to st-state
                       move "maximize" to ws-op-src
                       move 8 to ws-seg-len
                       move 8 to ws-app-len
                   end-if
                   perform push-op
               when ht-token(1:12) = "button.close"
                   move "close" to ws-op-src
                   move 5 to ws-seg-len
                   move 5 to ws-app-len
                   perform push-op
               when ht-token(1:9) = "tabclose."
                   move ht-token(10:2) to ws-num2s
                   perform atoi-on-num2s
                   move tmp-v to tmp-a
                   add 1 to tmp-a                *> 0-based -> 1-based
                   move "close-tab " to ws-op-src
                   move 10 to ws-seg-len
                   move 10 to ws-app-len
                   perform append-num-op
                   perform push-op
                   perform remove-tab
               when ht-token(1:4) = "tab."
                   move ht-token(5:2) to ws-num2s
                   perform atoi-on-num2s
                   move tmp-v to st-tab
                   move st-tab to tmp-a
                   move "activate-tab " to ws-op-src
                   move 13 to ws-seg-len
                   move 13 to ws-app-len
                   perform append-num-op
                   perform push-op
               when ht-token(1:9) = "splitter."
                   move ht-token(10:2) to ws-num2s
                   perform atoi-on-num2s
                   move tmp-v to dr-sid
                   move dr-sid to tmp-a
                   move tmp-v to dr-sid
                   move 3 to dr-mode
                   move ts-x to dr-lastX
                   move ts-y to dr-lastY
                   move "splitter.start " to ws-op-src
                   move 15 to ws-seg-len
                   move 15 to ws-app-len
                   perform append-num-op
                   perform push-op
               when ht-token(1:12) = "panelheader."
                   move "panel.drag " to ws-op-src
                   move 11 to ws-seg-len
                   move 11 to ws-app-len
                   move ht-token(13:20) to ws-seg(1:20)
                   compute tmp-i = 0
                   perform until tmp-i >= 20
                       add 1 to tmp-i
                       move ws-seg(tmp-i:1) to ws-arg
                       if ws-arg = space
                           exit perform
                       end-if
                   end-perform
                   subtract 1 from tmp-i
                   compute tmp-off = ws-app-len + 1
                    move ws-seg(1:tmp-i) to ws-op-src(tmp-off:tmp-i)
                   add tmp-i to ws-app-len
                   perform push-op
               when ht-token(1:5) = "menu."
                   move "menu.command " to ws-op-src
                   move 13 to ws-seg-len
                   move 13 to ws-app-len
                   move ht-token(6:20) to ws-seg(1:20)
                   move 0 to tmp-i
                   perform until tmp-i >= 20
                       add 1 to tmp-i
                       move ws-seg(tmp-i:1) to ws-arg
                       if ws-arg = space
                           exit perform
                       end-if
                   end-perform
                   subtract 1 from tmp-i
                   compute tmp-off = ws-app-len + 1
                    move ws-seg(1:tmp-i) to ws-op-src(tmp-off:tmp-i)
                   add tmp-i to ws-app-len
                   perform push-op
                   move 0 to st-menu
           end-evaluate
           .
       append-edge.
      *> ws-op-src 已含前缀；追加 dr-edge（已在 ws-seg? 不，dr-edge 是独立字段）
           move dr-edge to ws-seg(1:8)
           move 0 to tmp-i
           perform until tmp-i >= 8
               add 1 to tmp-i
               move ws-seg(tmp-i:1) to ws-arg
               if ws-arg = space
                   exit perform
               end-if
           end-perform
           subtract 1 from tmp-i
           compute tmp-off = ws-app-len + 1
                    move ws-seg(1:tmp-i) to ws-op-src(tmp-off:tmp-i)
           add tmp-i to ws-app-len
           .
       append-num-op.
      *> ws-op-src 已含前缀；追加 tmp-a 的十进制
           perform itoa-num
           compute tmp-off = ws-app-len + 1
            move ws-out(1:ws-ol) to ws-op-src(tmp-off:ws-ol)
           add ws-ol to ws-app-len
           .
       atoi-on-num2s.
      *> ws-num2s -> tmp-v（两位数字符串）
           call "atoi" using ws-num2s tmp-v
           .
       remove-tab.
      *> 删除 tmp-a 号标签，activeTab 夹取，空则 close
           move 1 to tmp-i
           perform until tmp-i > sc-tabCount
               if tmp-i = tmp-a
                  *> 压缩表：把 tmp-i+1.. 前移
                   move tmp-i to tmp-j
                   perform until tmp-j >= sc-tabCount
                       move sc-tabItem(tmp-j + 1) to sc-tabItem(tmp-j)
                       move sc-tabLen(tmp-j + 1) to sc-tabLen(tmp-j)
                       add 1 to tmp-j
                   end-perform
                   subtract 1 from sc-tabCount
                   exit perform
               end-if
               add 1 to tmp-i
           end-perform
           if st-tab > sc-tabCount - 1
               compute tmp-i = sc-tabCount - 1
               if tmp-i < 0
                   move 0 to tmp-i
               end-if
               move tmp-i to st-tab
           end-if
           if st-tab < 0
               move 0 to st-tab
           end-if
           if sc-tabCount = 0
               move "close" to ws-op-src
               move 5 to ws-seg-len
               move 5 to ws-app-len
               perform push-op
           end-if
           .
       start-drag-move.
           move 1 to dr-mode
           move 0 to dr-snapped
           move ts-x to dr-lastX
           move ts-y to dr-lastY
           move "drag.start move" to ws-op-src
           move 15 to ws-seg-len
           move 15 to ws-app-len
           perform push-op
           .
       move-dispatch.
           evaluate TRUE
               when dr-mode = 1
                   compute tmp-dx = ts-x - dr-lastX
                   compute tmp-dy2 = ts-y - dr-lastY
                   move ts-x to dr-lastX
                   move ts-y to dr-lastY
                   move "window.move " to ws-op-src
                   move 12 to ws-seg-len
                   move 12 to ws-app-len
                   move tmp-dx to tmp-a
                   perform append-num-op
                   compute tmp-off = ws-app-len + 1
            move cn-sp to ws-op-src(tmp-off:1)
                   add 1 to ws-app-len
                   move tmp-dy2 to tmp-a
                   perform append-num-op
                   perform push-op
                   if dr-snapped = 0
                       if ts-y <= 6
                           move "snap.top" to ws-op-src
                           move 8 to ws-seg-len
                           move 8 to ws-app-len
                           perform push-op
                           move 1 to dr-snapped
                       else
                           if ts-x <= 6
                               move "snap.left" to ws-op-src
                               move 9 to ws-seg-len
                               move 9 to ws-app-len
                               perform push-op
                               move 1 to dr-snapped
                           else
                               compute tmp-a = sc-w - 6
                               if ts-x >= tmp-a
                                   move "snap.right" to ws-op-src
                                   move 10 to ws-seg-len
                                   move 10 to ws-app-len
                                   perform push-op
                                   move 1 to dr-snapped
                               end-if
                           end-if
                       end-if
                   end-if
               when dr-mode = 2
                   compute tmp-dx = ts-x - dr-lastX
                   compute tmp-dy2 = ts-y - dr-lastY
                   move ts-x to dr-lastX
                   move ts-y to dr-lastY
                   move "resize " to ws-op-src
                   move 7 to ws-seg-len
                   move 7 to ws-app-len
                   move dr-edge to ws-seg(1:8)
                   move 0 to tmp-i
                   perform until tmp-i >= 8
                       add 1 to tmp-i
                       move ws-seg(tmp-i:1) to ws-arg
                       if ws-arg = space
                           exit perform
                       end-if
                   end-perform
                   subtract 1 from tmp-i
                   compute tmp-off = ws-app-len + 1
                    move ws-seg(1:tmp-i) to ws-op-src(tmp-off:tmp-i)
                   add tmp-i to ws-app-len
                   compute tmp-off = ws-app-len + 1
            move cn-sp to ws-op-src(tmp-off:1)
                   add 1 to ws-app-len
                   move tmp-dx to tmp-a
                   perform append-num-op
                   compute tmp-off = ws-app-len + 1
            move cn-sp to ws-op-src(tmp-off:1)
                   add 1 to ws-app-len
                   move tmp-dy2 to tmp-a
                   perform append-num-op
                   perform push-op
               when dr-mode = 3
                   perform splitter-move
               when OTHER
                   perform layout-engine
                   perform hit-current
                   if ht-token(1:ht-len) not = hv-token(1:hv-len)
                       move ht-token(1:ht-len) to hv-token
                       move ht-len to hv-len
                       move "hover " to ws-op-src
                       move 6 to ws-seg-len
                       move 6 to ws-app-len
                       move ht-token(1:ht-len) to ws-op-src(7:ht-len)
                       add ht-len to ws-app-len
                       perform push-op
                   end-if
           end-evaluate
           .
       splitter-move.
      *> 重算布局找当前 splitter，按位置更新 ratio（clamp 200..800）
           perform layout-engine
           move 1 to tmp-i
           perform until tmp-i > sp-count
               if sp-id(tmp-i) = dr-sid
                   exit perform
               end-if
               add 1 to tmp-i
           end-perform
           if tmp-i <= sp-count
               if sp-axis(tmp-i) = "h"
                   compute tmp-pos = ts-x - sp-rectX(tmp-i)
               else
                   compute tmp-pos = ts-y - sp-rectY(tmp-i)
               end-if
               compute tmp-half = sp-avail(tmp-i) / 2
               compute tmp-a = (1000 * tmp-pos + tmp-half) / sp-avail(tmp-i)
               if tmp-a < 200
                   move 200 to tmp-a
               end-if
               if tmp-a > 800
                   move 800 to tmp-a
               end-if
               move tmp-a to rov-ratio(tmp-i)
               move tmp-a to fr-ratio-v(tmp-i)
               move 1 to frv(tmp-i)
               move 1 to rov(tmp-i)
               move "splitter " to ws-op-src
               move 9 to ws-seg-len
               move 9 to ws-app-len
               move dr-sid to tmp-a
               perform append-num-op
               compute tmp-off = ws-app-len + 1
            move cn-sp to ws-op-src(tmp-off:1)
               add 1 to ws-app-len
               move tmp-a to tmp-b2
               move rov-ratio(tmp-i) to tmp-a
               perform append-num-op
               perform push-op
           end-if
           .
       up-dispatch.
       *> dr-mode=0（无拖拽）不产生 op
           if dr-mode = 0
               exit paragraph
           end-if
           evaluate dr-mode
               when 1
                   move "drag.end" to ws-op-src
                   move 8 to ws-seg-len
                   move 8 to ws-app-len
               when 2
                   move "resize.end" to ws-op-src
                   move 10 to ws-seg-len
                   move 10 to ws-app-len
               when 3
                   move "splitter.end" to ws-op-src
                   move 12 to ws-seg-len
                   move 12 to ws-app-len
           end-evaluate
           perform push-op
           move 0 to dr-mode
           .
       *> ======================= canonical 输出 =======================
       emit-canonical.
      *> 末次布局（含全部 ratio 覆盖）
           perform layout-engine
       *> L 行已由 push-nrect 直接写入 ob-text(1..ob-i-1)
            compute ob-count = ob-i - 1
      *> H 行
           move 1 to it-h
           perform until it-h > sc-hitCount
               move "H " to ws-app-str
               move 2 to ws-app-len
               move rhx(it-h) to tmp-a
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               add ws-ol to ws-app-len
               compute tmp-off = ws-app-len + 1
                move cn-sp to ws-app-str(tmp-off:1)
               add 1 to ws-app-len
               move rhy(it-h) to tmp-a
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               add ws-ol to ws-app-len
               compute tmp-off = ws-app-len + 1
                move cn-sp to ws-app-str(tmp-off:1)
               add 1 to ws-app-len
               compute tmp-off = ws-app-len + 1
                move rht(it-h) to ws-app-str(tmp-off:32)
                add 32 to ws-app-len
                move ws-app-str(1:ws-app-len) to ob-text(ob-i)
               perform trim-trail-ob2
               add 1 to ob-i
               add 1 to ob-count
               add 1 to it-h
           end-perform
      *> O 行
           move 1 to it-o
           perform until it-o > op-count
               move "O " to ob-text(ob-i)
               move op-text(it-o) to ob-text(ob-i)(3:64)
               move 66 to tmp-j
               perform trim-trail-ob3
               compute ob-len(ob-i) = tmp-j
               add 1 to ob-i
               add 1 to ob-count
               add 1 to it-o
           end-perform
      *> S 行
               move "S active=" to ws-app-str
               move 9 to ws-app-len
               if st-active = 1
                   compute tmp-off = ws-app-len + 1
                move "1" to ws-app-str(tmp-off:1)
               else
                   compute tmp-off = ws-app-len + 1
                move "0" to ws-app-str(tmp-off:1)
               end-if
               add 1 to ws-app-len
               compute tmp-off = ws-app-len + 1
                move " state=" to ws-app-str(tmp-off:7)
               add 7 to ws-app-len
               compute tmp-off = ws-app-len + 1
                move st-state to ws-app-str(tmp-off:16)
               move 16 to tmp-i
               perform until tmp-i <= 1
                   compute tmp-off2 = tmp-off + tmp-i
                   move ws-app-str(tmp-off2:1) to ws-arg
                   if ws-arg not = space
                       exit perform
                   end-if
                   subtract 1 from tmp-i
               end-perform
               compute tmp-off2 = tmp-off + tmp-i
               move tmp-off2 to ws-app-len
               compute tmp-off = ws-app-len + 1
                move " tab=" to ws-app-str(tmp-off:5)
               add 5 to ws-app-len
               move st-tab to tmp-a
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               add ws-ol to ws-app-len
               compute tmp-off = ws-app-len + 1
                move " menu=" to ws-app-str(tmp-off:6)
               add 6 to ws-app-len
               move st-menu to tmp-a
               perform itoa-num
               compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
               add ws-ol to ws-app-len
               compute tmp-off = ws-app-len + 1
                move " ratios=" to ws-app-str(tmp-off:8)
               add 8 to ws-app-len
               move 0 to tmp-j
               move 1 to tmp-i
               perform until tmp-i > sp-count
                   if frv(tmp-i) = 1
                       if tmp-j = 0
                           move 1 to tmp-j
                       else
                           compute tmp-off = ws-app-len + 1
                            move cn-semicolon to ws-app-str(tmp-off:1)
                           add 1 to ws-app-len
                       end-if
                       move tmp-i to tmp-a
                       perform itoa-num
                       compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
                       add ws-ol to ws-app-len
                       compute tmp-off = ws-app-len + 1
                            move cn-colon to ws-app-str(tmp-off:1)
                       add 1 to ws-app-len
                       move fr-ratio-v(tmp-i) to tmp-a
                       perform itoa-num
                       compute tmp-off = ws-app-len + 1
                move ws-out(1:ws-ol) to ws-app-str(tmp-off:ws-ol)
                       add ws-ol to ws-app-len
                   end-if
                   add 1 to tmp-i
               end-perform
               if tmp-j = 0
                   compute tmp-off = ws-app-len + 1
                    move cn-dash to ws-app-str(tmp-off:1)
                   add 1 to ws-app-len
               end-if
               move ws-app-str(1:ws-app-len) to ob-text(ob-i)
               compute ob-len(ob-i) = ws-app-len
               add 1 to ob-i
               add 1 to ob-count
      *> END 行
               move "END" to ob-text(ob-i)
               move 3 to ob-len(ob-i)
               add 1 to ob-count
      *> 输出：首行 + L/H/O/S + END，LF 结尾
           move "BWRE/1" to ob-hdr
           move 7 to ob-len-hdr
           move " " to ob-hdr(7:1)
           move ws-lang to ob-hdr(8:17)
               perform trim-trail-ob4
               display ob-hdr(1:ob-len-hdr)
               move 1 to tmp-j
               perform until tmp-j > ob-count
                   display ob-text(tmp-j)(1:ob-len(tmp-j))
                   add 1 to tmp-j
               end-perform
               stop run
           .
       trim-trail.
      *> ws-app-str 尾部去空格（长度回写 ws-app-len）——用于 32 宽字段
           move 32 to tmp-i
           perform until tmp-i <= 1
               move ws-app-str(tmp-i:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           move tmp-i to tmp-j
           compute ws-app-len = tmp-j
           .
       trim-trail-role.
       *> ws-app-str 中 16 宽 role 字段去尾空格（从 ws-app-len 起）
            move 16 to tmp-j
            perform until tmp-j <= 1
                compute tmp-off = ws-app-len + tmp-j
                move ws-app-str(tmp-off:1) to ws-arg
                if ws-arg not = space
                    exit perform
                end-if
                subtract 1 from tmp-j
            end-perform
            compute ws-app-len = ws-app-len + tmp-j - 1
            .
       trim-trail-ob.
      *> ob-text 行尾去空格（16 宽 role 字段后）
           move 16 to tmp-i
           perform until tmp-i <= 1
               move ob-text(ob-i)(tmp-off:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           compute ws-app-len = ws-app-len + tmp-i
           .
       trim-trail-ob2.
      *> H 行 32 宽 token 字段去尾空格
           move 32 to tmp-i
           perform until tmp-i <= 1
               compute tmp-off = ws-app-len - 32 + tmp-i
                move ws-app-str(tmp-off:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           compute ob-len(ob-i) = ws-app-len - 32 + tmp-i
           .
       trim-trail-ob3.
      *> O 行 64 宽字段去尾空格（从 tmp-j 起）
           perform until tmp-j <= 3
               move ob-text(ob-i)(tmp-j:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-j
           end-perform
           .
       trim-trail-ob4.
      *> 首行 lang 字段（16 宽）去尾空格
           move 16 to tmp-i
           perform until tmp-i <= 1
               compute tmp-off = 7 + tmp-i
            move ob-hdr(tmp-off:1) to ws-arg
               if ws-arg not = space
                   exit perform
               end-if
               subtract 1 from tmp-i
           end-perform
           compute ob-len-hdr = 7 + tmp-i
           .
       end program bwre_cobol.
