>>SOURCE FORMAT FREE
      *> BWRE/1 engine -- COBOL port of spec/reference/engine.mjs
      *>
      *> GnuCOBOL 3 program. It is a complete batch simulation of the BWRE/1
      *> interaction state machine: scene parse -> layout -> hit-test -> events ->
      *> canonical text. COBOL has no practical GUI event loop, so the canonical
      *> output is produced in one pass instead of driving a live window.
      *>
      *> Integer-only: split ratios are permille (0.72 -> 720) parsed from the
      *> decimal string. The dock tree is walked with an explicit frame stack
      *> because COBOL paragraphs are not recursive.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. BWRE.

       ENVIRONMENT DIVISION.
       CONFIGURATION SECTION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT SCENE-FILE ASSIGN TO WS-SCENE-PATH
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-FS.
           SELECT EVENT-FILE ASSIGN TO WS-EVENTS-PATH
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-FS2.

       DATA DIVISION.
       FILE SECTION.
       FD SCENE-FILE.
       01 SCENE-REC PIC X(640).
       FD EVENT-FILE.
       01 EVENT-REC PIC X(640).

       WORKING-STORAGE SECTION.
       01 WS-FS PIC XX.
       01 WS-FS2 PIC XX.
       01 WS-SCENE-PATH PIC X(512).
       01 WS-EVENTS-PATH PIC X(512).
       01 WS-HAS-EVENTS PIC X VALUE 'N'.
       01 WS-EOF PIC X VALUE 'N'.
       01 WS-LANG PIC X(32) VALUE 'cobol'.
       01 WS-CMD PIC X(2048).

      *> ---- tokenizer / scratch -------------------------------------------
       01 WS-TOK.
          05 WS-TOKE PIC X(256) OCCURS 64 TIMES.
       01 WS-NTOK PIC 9(9) COMP.
       01 WS-I PIC 9(9) COMP.
       01 WS-J PIC 9(9) COMP.
       01 WS-K PIC 9(9) COMP.
       01 WS-N PIC 9(9) COMP.
       01 WS-LEN PIC 9(9) COMP.
       01 WS-CH PIC X.
       01 WS-ESC PIC X VALUE 'Y'.
       01 WS-LINE PIC X(2048).
       01 WS-TMP PIC X(256).
       01 WS-TMP2 PIC X(256).
       01 WS-TL PIC 9(9) COMP.
       01 WS-TF PIC 9(9) COMP.
       01 WS-NUMED PIC -(10)9.
       01 WS-NUMSTR PIC X(24).
       01 WS-LP PIC 9(9) COMP.
       01 WS-OUT PIC X(640).
       01 WS-VAL PIC S9(18) COMP.
       01 WS-NEG PIC 9(9) COMP.
       01 WS-DIG PIC 9.
       01 WS-DOT PIC 9(9) COMP.
       01 WS-IP PIC S9(18) COMP.
       01 WS-FP PIC S9(18) COMP.
       01 WS-PAD PIC X(3).
       01 WS-DN PIC S9(18) COMP.
       01 WS-DD PIC S9(18) COMP.
       01 WS-DQ PIC S9(18) COMP.
       01 WS-DR PIC S9(18) COMP.

      *> ---- scene ---------------------------------------------------------
       01 SC.
          05 SC-ID PIC X(256).
          05 SC-W PIC 9(9) COMP VALUE 800.
          05 SC-H PIC 9(9) COMP VALUE 600.
          05 SC-DPI PIC 9(9) COMP VALUE 1.
          05 SC-STATE PIC X(32) VALUE 'normal'.
          05 SC-ACTIVE PIC 9(9) COMP VALUE 1.
          05 SC-TITLE PIC X(256).
          05 SC-TITLEH PIC 9(9) COMP VALUE 40.
          05 SC-TABH PIC 9(9) COMP VALUE 32.
          05 SC-PANELH PIC 9(9) COMP VALUE 28.
          05 SC-STATUSH PIC 9(9) COMP VALUE 24.
          05 SC-SPLITW PIC 9(9) COMP VALUE 6.
          05 SC-BTNW PIC 9(9) COMP VALUE 46.
          05 SC-RADIUS PIC 9(9) COMP VALUE 8.
          05 SC-NNODES PIC 9(9) COMP VALUE 0.
          05 SC-ROOT PIC 9(9) COMP VALUE 0.
          05 SC-STACK PIC 9(9) COMP OCCURS 64 TIMES.
          05 SC-NTABS PIC 9(9) COMP VALUE 0.
          05 SC-TABS PIC X(256) OCCURS 32 TIMES.
          05 SC-ACTIVETAB PIC 9(9) COMP VALUE 0.
          05 SC-MENU PIC 9(9) COMP VALUE 0.
          05 SC-MENUN PIC 9(9) COMP VALUE 0.
          05 SC-MENUITEMS PIC X(256) OCCURS 32 TIMES.
          05 SC-NHITS PIC 9(9) COMP VALUE 0.
          05 SC-HITX PIC S9(9) COMP OCCURS 96 TIMES.
          05 SC-HITY PIC S9(9) COMP OCCURS 96 TIMES.
       01 SC-NODES.
          05 SC-NODE OCCURS 64 TIMES.
             10 ND-PANEL PIC X VALUE 'Y'.
             10 ND-AXIS PIC X VALUE 'h'.
             10 ND-RATIO PIC S9(9) COMP VALUE 500.
             10 ND-NAME PIC X(256).
             10 ND-C1 PIC 9(9) COMP VALUE 0.
             10 ND-C2 PIC 9(9) COMP VALUE 0.
             10 ND-NCH PIC 9(9) COMP VALUE 0.

      *> ---- layout --------------------------------------------------------
       01 L.
          05 L-NRECT PIC 9(9) COMP VALUE 0.
          05 L-NSPLIT PIC 9(9) COMP VALUE 0.
          05 L-RECT OCCURS 192 TIMES.
             10 LR-ID PIC X(256).
             10 LR-ROLE PIC X(64).
             10 LR-X PIC S9(9) COMP.
             10 LR-Y PIC S9(9) COMP.
             10 LR-W PIC S9(9) COMP.
             10 LR-H PIC S9(9) COMP.
          05 L-SPLIT OCCURS 64 TIMES.
             10 LS-SID PIC 9(9) COMP.
             10 LS-AXIS PIC X.
             10 LS-RATIO PIC S9(9) COMP.
             10 LS-RX PIC S9(9) COMP.
             10 LS-RY PIC S9(9) COMP.
             10 LS-RW PIC S9(9) COMP.
             10 LS-RH PIC S9(9) COMP.
             10 LS-SX PIC S9(9) COMP.
             10 LS-SY PIC S9(9) COMP.
             10 LS-SW PIC S9(9) COMP.
             10 LS-SH PIC S9(9) COMP.
             10 LS-AVAIL PIC S9(9) COMP.
       01 RATIOS PIC 9(9) COMP OCCURS 64 TIMES.
       01 WS-USERAT PIC X VALUE 'N'.
       01 WS-PX PIC S9(9) COMP.
       01 WS-PY PIC S9(9) COMP.
       01 WS-PW PIC S9(9) COMP.
       01 WS-PH PIC S9(9) COMP.
       01 WS-PID PIC X(256).
       01 WS-PROLE PIC X(64).

      *> ---- layout frame stack (explicit recursion) ------------------------
       01 FSTK.
          05 FSTK-N PIC 9(9) COMP VALUE 0.
          05 FR OCCURS 64 TIMES.
             10 FR-NODE PIC 9(9) COMP.
             10 FR-X PIC S9(9) COMP.
             10 FR-Y PIC S9(9) COMP.
             10 FR-W PIC S9(9) COMP.
             10 FR-H PIC S9(9) COMP.
             10 FR-ST PIC 9(9) COMP.
             10 FR-SID PIC 9(9) COMP.

      *> ---- hit rows ------------------------------------------------------
       01 HR.
          05 HR-N PIC 9(9) COMP VALUE 0.
          05 HR-ROW OCCURS 96 TIMES.
             10 HR-X PIC S9(9) COMP.
             10 HR-Y PIC S9(9) COMP.
             10 HR-TOK PIC X(256).

      *> ---- events / ops --------------------------------------------------
       01 EV.
          05 EV-N PIC 9(9) COMP VALUE 0.
          05 EV-ROW OCCURS 384 TIMES.
             10 EV-TYPE PIC X(32).
             10 EV-A PIC X(256).
             10 EV-B PIC X(256).
             10 EV-C PIC X(256).
       01 OPS.
          05 OPS-N PIC 9(9) COMP VALUE 0.
          05 OPS-L PIC X(256) OCCURS 384 TIMES.

      *> ---- machine state -------------------------------------------------
       01 ST-ACTIVE PIC 9(9) COMP.
       01 ST-STATE PIC X(32).
       01 ST-TAB PIC S9(9) COMP.
       01 ST-MENU PIC 9(9) COMP.
       01 DRAG-MODE PIC 9(9) COMP VALUE 0.
       01 DRAG-EDGE PIC X(32).
       01 DRAG-SID PIC 9(9) COMP VALUE 0.
       01 LASTX PIC S9(9) COMP.
       01 LASTY PIC S9(9) COMP.
       01 SNAPPED PIC X VALUE 'N'.
       01 HOVER PIC X(256).
       01 HOVER-SET PIC X VALUE 'N'.
       01 WS-TOK2 PIC X(256).
       01 WS-FID PIC X(256).
       01 WS-FIX PIC 9(9) COMP.
       01 WS-HX PIC S9(9) COMP.
       01 WS-HY PIC S9(9) COMP.
       01 WS-HSSTATE PIC X(32).
       01 WS-HSMENU PIC 9(9) COMP.
       01 WS-AXIS PIC X.
       01 WS-AVAIL PIC S9(9) COMP.
       01 WS-RATIO PIC S9(9) COMP.
       01 WS-A PIC S9(9) COMP.
       01 WS-LO PIC S9(9) COMP.
       01 WS-HI PIC S9(9) COMP.
       01 WS-SID PIC 9(9) COMP.
       01 WS-POS PIC S9(9) COMP.
       01 WS-OK PIC X.

