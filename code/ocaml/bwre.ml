(* BWRE/1 engine — OCaml port.
   Integer-only layout: ratios are permille integers and split sizes use
   a = floor((avail*permille + 500)/1000). No floating point. *)

let min_child = 120
let resize_edge = 6

let clamp v a b = if v < a then a else if v > b then b else v

type rect = { r_id : string; r_role : string; r_x : int; r_y : int; r_w : int; r_h : int }

(* s_rect is the rect of the split node itself; s_box is the splitter rect. *)
type split = { s_id : int; s_axis : char; s_ratio : int; s_rect : rect; s_box : rect; s_avail : int }

type layout = { l_rects : rect list; l_splits : split list }

type metrics = { m_title : int; m_tab : int; m_panel : int; m_status : int; m_split : int; m_btn : int }

type dock = DPanel of string | DSplit of char * int * dock * dock

type rawnode = RLeaf of string | RSplit of char * int

type scene = {
  sc_id : string;
  sc_w : int;
  sc_h : int;
  sc_state : string;
  sc_active : int;
  sc_title : string;
  sc_theme : (string * string) list;
  sc_dock : dock option;
  mutable sc_tabs : string list;
  mutable sc_active_tab : int;
  mutable sc_menu : int;
  sc_menu_items : string list;
  sc_hits : (int * int) list;
}

type event = { e_type : string; e_a : string; e_b : string }

(* ---------- text helpers ---------- *)

let is_space c = c = ' ' || c = '\t' || c = '\r' || c = '\n' || c = '\011' || c = '\012'

let trim s =
  let n = String.length s in
  let i = ref 0 in
  while !i < n && is_space s.[!i] do incr i done;
  let j = ref (n - 1) in
  while !j >= !i && is_space s.[!j] do decr j done;
  if !j < !i then "" else String.sub s !i (!j - !i + 1)

(* Number of Unicode code points, used for tab widths (UTF-8 input). *)
let utf8_len s =
  let n = String.length s in
  let i = ref 0 and count = ref 0 in
  while !i < n do
    let c = Char.code s.[!i] in
    if c < 0x80 then incr i
    else if c < 0xE0 then i := !i + 2
    else if c < 0xF0 then i := !i + 3
    else i := !i + 4;
    incr count
  done;
  !count

let tokenize line =
  let n = String.length line in
  let out = ref [] in
  let i = ref 0 in
  while !i < n do
    while !i < n && is_space line.[!i] do incr i done;
    if !i < n then begin
      let buf = Buffer.create 16 in
      if line.[!i] = '"' then begin
        incr i;
        let stop = ref false in
        while not !stop do
          if !i >= n then stop := true
          else if line.[!i] = '\\' && !i + 1 < n then begin
            Buffer.add_char buf line.[!i + 1];
            i := !i + 2
          end else if line.[!i] = '"' then begin
            incr i; stop := true
          end else begin
            Buffer.add_char buf line.[!i]; incr i
          end
        done
      end else begin
        while !i < n && not (is_space line.[!i]) do
          Buffer.add_char buf line.[!i]; incr i
        done
      end;
      out := Buffer.contents buf :: !out
    end
  done;
  List.rev !out

let lines_of text =
  String.split_on_char '\n' text
  |> List.map (fun l ->
      let n = String.length l in
      if n > 0 && l.[n - 1] = '\r' then String.sub l 0 (n - 1) else l)

let read_int_def s =
  let n = String.length s in
  let i = ref 0 and neg = ref false in
  if n > 0 && s.[0] = '-' then begin neg := true; i := 1 end;
  let v = ref 0 in
  while !i < n && s.[!i] >= '0' && s.[!i] <= '9' do
    v := (!v * 10) + (Char.code s.[!i] - 48);
    incr i
  done;
  if !neg then - !v else !v

(* Decimal string -> integer permille, by digit parsing only. *)
let permille s =
  let s = trim s in
  let n = String.length s in
  let i = ref 0 and neg = ref false in
  if n > 0 && s.[0] = '-' then begin neg := true; i := 1 end;
  let dot = try String.index_from s !i '.' with Not_found -> n in
  let ip = if dot > !i then String.sub s !i (dot - !i) else "0" in
  let fp =
    if dot >= n then "000"
    else begin
      let raw = String.sub s (dot + 1) (n - dot - 1) in
      if String.length raw >= 3 then String.sub raw 0 3
      else raw ^ String.make (3 - String.length raw) '0'
    end
  in
  let digits t =
    let v = ref 0 in
    String.iter (fun c -> if c >= '0' && c <= '9' then v := (!v * 10) + (Char.code c - 48)) t;
    !v
  in
  let v = (digits ip * 1000) + digits fp in
  if !neg then -v else v

(* ---------- scene ---------- *)

let default_theme = [
  ("bg", "#1b1b1b"); ("chrome", "#2b2b2b"); ("border", "#0e0e0e"); ("text", "#d6d6d6");
  ("accent", "#2d7ff9"); ("panel", "#232323"); ("panelHeader", "#2f2f2f");
  ("tabActive", "#3a3a3a"); ("tabIdle", "#262626"); ("btnHover", "#3f3f3f");
  ("radius", "8"); ("titleH", "40"); ("tabH", "32"); ("panelH", "28");
  ("statusH", "24"); ("splitW", "6"); ("btnW", "46");
]

let theme_set theme kv =
  match String.index_opt kv '=' with
  | Some p when p > 0 ->
      let k = String.sub kv 0 p in
      let v = String.sub kv (p + 1) (String.length kv - p - 1) in
      (k, v) :: List.remove_assoc k theme
  | _ -> theme

let at i xs = try Some (List.nth xs i) with _ -> None
let at_s i xs = match at i xs with Some s -> s | None -> ""

(* Rebuild the depth-first dock lines into a tree. *)
let rec build_tree depth dl =
  match dl with
  | [] -> failwith "dock: truncated tree"
  | (d, node) :: rest ->
      if d <> depth then failwith "dock: bad depth";
      match node with
      | RLeaf name -> (DPanel name, rest)
      | RSplit (ax, r) ->
          let c1, r1 = build_tree (depth + 1) rest in
          let c2, r2 = build_tree (depth + 1) r1 in
          (DSplit (ax, r, c1, c2), r2)

let parse_scene text =
  let sc_ref = ref {
    sc_id = "scene"; sc_w = 800; sc_h = 600; sc_state = "normal"; sc_active = 1;
    sc_title = "BWRE"; sc_theme = default_theme; sc_dock = None; sc_tabs = [];
    sc_active_tab = 0; sc_menu = 0; sc_menu_items = []; sc_hits = [];
  } in
  let dock_lines = ref [] in
  List.iter (fun raw ->
    let line = trim raw in
    if String.length line > 0 && line.[0] <> '#' then begin
      match tokenize line with
      | [] -> ()
      | k :: _ ->
          (match k with
           | "scene" ->
               let t = tokenize line in
               sc_ref := { !sc_ref with
                 sc_id = at_s 1 t;
                 sc_w = read_int_def (at_s 2 t);
                 sc_h = read_int_def (at_s 3 t);
                 sc_state = at_s 5 t;
                 sc_active = read_int_def (at_s 6 t);
                 sc_title = (match at 7 t with Some s -> s | None -> "BWRE") }
           | "theme" ->
               let t = tokenize line in
               let th = List.fold_left theme_set !sc_ref.sc_theme (List.tl t) in
               sc_ref := { !sc_ref with sc_theme = th }
           | "dock" ->
               let t = tokenize line in
               let d = read_int_def (at_s 1 t) in
               let node =
                 if at_s 2 t = "panel" then RLeaf (at_s 3 t)
                 else RSplit (String.get (at_s 2 t) 0, permille (at_s 3 t))
               in
               dock_lines := (d, node) :: !dock_lines
           | "tabs" ->
               let t = tokenize line in
               sc_ref := { !sc_ref with sc_tabs = List.tl (List.tl t) }
           | "active" ->
               let t = tokenize line in
               sc_ref := { !sc_ref with sc_active_tab = read_int_def (at_s 1 t) }
           | "menu" ->
               let t = tokenize line in
               sc_ref := { !sc_ref with
                 sc_menu = read_int_def (at_s 1 t);
                 sc_menu_items = (match t with _ :: _ :: _ :: rest -> rest | _ -> []) }
           | "hits" -> sc_ref := { !sc_ref with sc_hits = [] }
           | "hit" ->
               let t = tokenize line in
               sc_ref := { !sc_ref with
                 sc_hits = !sc_ref.sc_hits @ [ (read_int_def (at_s 1 t), read_int_def (at_s 2 t)) ] }
           | _ -> ())
    end) (lines_of text);
  let dl = List.rev !dock_lines in
  let dock = match dl with
    | [] -> None
    | _ -> let d, _ = build_tree 0 dl in Some d
  in
  { !sc_ref with sc_dock = dock }

let parse_events text =
  List.filter_map (fun raw ->
      let line = trim raw in
      if String.length line = 0 || line.[0] = '#' then None
      else
        let t = tokenize line in
        match t with
        | [] -> None
        | k :: _ -> Some { e_type = k; e_a = at_s 1 t; e_b = at_s 2 t })
    (lines_of text)

(* ---------- layout ---------- *)

let theme_get sc k d =
  match List.assoc_opt k sc.sc_theme with
  | Some v -> (match int_of_string_opt v with Some i -> i | None -> d)
  | None -> d

let metrics sc =
  { m_title = theme_get sc "titleH" 40;
    m_tab = theme_get sc "tabH" 32;
    m_panel = theme_get sc "panelH" 28;
    m_status = theme_get sc "statusH" 24;
    m_split = theme_get sc "splitW" 6;
    m_btn = theme_get sc "btnW" 46 }

let layout sc ratios =
  let m = metrics sc in
  let w = sc.sc_w and h = sc.sc_h in
  let bw = m.m_btn in
  let rects = ref [] in
  let splits = ref [] in
  let push id role x y rw rh =
    rects := { r_id = id; r_role = role; r_x = x; r_y = y; r_w = rw; r_h = rh } :: !rects in
  push "frame" "frame" 0 0 w h;
  push "titlebar" "titlebar" 0 0 w m.m_title;
  push "button.min" "button" (w - 3 * bw) 0 bw m.m_title;
  push "button.max" "button" (w - 2 * bw) 0 bw m.m_title;
  push "button.close" "button" (w - bw) 0 bw m.m_title;
  push "tabstrip" "tabstrip" 0 m.m_title w m.m_tab;
  let tx = ref 8 in
  List.iteri (fun i label ->
      let tw0 = clamp (60 + 7 * utf8_len label) 120 220 in
      let tw = if !tx + tw0 > w - 8 then max 0 (w - 8 - !tx) else tw0 in
      let ty = m.m_title in
      push (Printf.sprintf "tab.%d" i) "tab" !tx ty tw m.m_tab;
      let cx = !tx + tw - 24 in
      let cy = ty + ((m.m_tab - 16) / 2) in
      push (Printf.sprintf "tabclose.%d" i) "tabclose" cx cy 16 16;
      tx := !tx + tw + 2) sc.sc_tabs;
  push "statusbar" "statusbar" 0 (h - m.m_status) w m.m_status;
  let dy = m.m_title + m.m_tab in
  let dh = h - dy - m.m_status in
  push "docarea" "docarea" 0 dy w dh;
  let rec walk node r =
    match node with
    | DPanel name ->
        push ("panel." ^ name) "panel" r.r_x r.r_y r.r_w r.r_h;
        push ("panelheader." ^ name) "panelheader" r.r_x r.r_y r.r_w m.m_panel
    | DSplit (ax, ratio0, c1, c2) ->
        let horiz = ax = 'h' in
        let avail = (if horiz then r.r_w else r.r_h) - m.m_split in
        let sid = List.length !splits + 1 in
        let ratio = match Hashtbl.find_opt ratios sid with Some v -> v | None -> ratio0 in
        let a0 = (avail * ratio + 500) / 1000 in
        let lo = min min_child avail in
        let hi = avail - min min_child avail in
        let a = clamp a0 lo hi in
        let arect =
          if horiz then { r_id = ""; r_role = ""; r_x = r.r_x; r_y = r.r_y; r_w = a; r_h = r.r_h }
          else { r_id = ""; r_role = ""; r_x = r.r_x; r_y = r.r_y; r_w = r.r_w; r_h = a } in
        let box =
          if horiz then { r_id = ""; r_role = ""; r_x = r.r_x + a; r_y = r.r_y; r_w = m.m_split; r_h = r.r_h }
          else { r_id = ""; r_role = ""; r_x = r.r_x; r_y = r.r_y + a; r_w = r.r_w; r_h = m.m_split } in
        let brect =
          if horiz then { r_id = ""; r_role = ""; r_x = r.r_x + a + m.m_split; r_y = r.r_y; r_w = avail - a; r_h = r.r_h }
          else { r_id = ""; r_role = ""; r_x = r.r_x; r_y = r.r_y + a + m.m_split; r_w = r.r_w; r_h = avail - a } in
        splits := { s_id = sid; s_axis = ax; s_ratio = ratio; s_rect = r; s_box = box; s_avail = avail } :: !splits;
        walk c1 arect;
        push ("splitter." ^ string_of_int sid) "splitter" box.r_x box.r_y box.r_w box.r_h;
        walk c2 brect
  in
  (match sc.sc_dock with
   | None -> ()
   | Some d -> walk d { r_id = ""; r_role = ""; r_x = 0; r_y = dy; r_w = w; r_h = dh });
  if sc.sc_menu <> 0 then begin
    let mh = 32 and mw = 200 in
    push "menu" "menu" 8 m.m_title mw (mh * List.length sc.sc_menu_items);
    List.iteri (fun i _ ->
        push (Printf.sprintf "menu.%d" i) "menuitem" 8 (m.m_title + i * mh) mw mh)
      sc.sc_menu_items
  end;
  { l_rects = List.rev !rects; l_splits = List.rev !splits }

(* ---------- hit test ---------- *)

let inside r x y = x >= r.r_x && y >= r.r_y && x < r.r_x + r.r_w && y < r.r_y + r.r_h

let starts_with p s =
  String.length s >= String.length p && String.sub s 0 (String.length p) = p

let hit_test sc l x y st menu_open =
  let find id = List.find_opt (fun r -> r.r_id = id) l.l_rects in
  let menu_hit =
    if menu_open = 0 then None
    else match find "menu" with
      | Some mr when inside mr x y ->
          let n = List.length sc.sc_menu_items in
          let rec go i =
            if i >= n then Some "menu"
            else match find (Printf.sprintf "menu.%d" i) with
              | Some ir when inside ir x y -> Some (Printf.sprintf "menu.%d" i)
              | _ -> go (i + 1)
          in go 0
      | _ -> None in
  match menu_hit with
  | Some t -> t
  | None ->
      let resize =
        if st <> "normal" || x < 0 || x >= sc.sc_w || y < 0 || y >= sc.sc_h then None
        else
          let e = resize_edge in
          let lf = x < e and rg = x >= sc.sc_w - e and tp = y < e and bt = y >= sc.sc_h - e in
          if tp && lf then Some "resize.nw"
          else if tp && rg then Some "resize.ne"
          else if bt && lf then Some "resize.sw"
          else if bt && rg then Some "resize.se"
          else if tp then Some "resize.n"
          else if bt then Some "resize.s"
          else if lf then Some "resize.w"
          else if rg then Some "resize.e"
          else None in
      (match resize with
       | Some t -> t
       | None ->
           let btn = List.find_opt
               (fun id -> match find id with Some r -> inside r x y | None -> false)
               [ "button.close"; "button.max"; "button.min" ] in
           (match btn with
            | Some t -> t
            | None ->
                let rec tabs i =
                  if i >= List.length sc.sc_tabs then None
                  else
                    let c = find (Printf.sprintf "tabclose.%d" i) in
                    if (match c with Some r -> inside r x y | None -> false)
                    then Some (Printf.sprintf "tabclose.%d" i)
                    else
                      let tr = find (Printf.sprintf "tab.%d" i) in
                      if (match tr with Some r -> inside r x y | None -> false)
                      then Some (Printf.sprintf "tab.%d" i)
                      else tabs (i + 1) in
                (match tabs 0 with
                 | Some t -> t
                 | None ->
                     let sp = List.find_opt (fun s -> inside s.s_box x y) l.l_splits in
                     (match sp with
                      | Some s -> Printf.sprintf "splitter.%d" s.s_id
                      | None ->
                          let hdr = List.find_opt
                              (fun r -> r.r_role = "panelheader" && inside r x y) l.l_rects in
                          (match hdr with
                           | Some r -> "panelheader." ^ String.sub r.r_id 12 (String.length r.r_id - 12)
                           | None ->
                               if (match find "tabstrip" with Some r -> inside r x y | None -> false) then "tabstrip"
                               else if (match find "titlebar" with Some r -> inside r x y | None -> false) then "caption"
                               else if (match find "statusbar" with Some r -> inside r x y | None -> false) then "statusbar"
                               else if x >= 0 && y >= 0 && x < sc.sc_w && y < sc.sc_h then "client"
                               else "outside")))))

(* ---------- interaction state machine ---------- *)

type drag = {
  d_mode : string;
  d_edge : string;
  d_sid : int;
  mutable d_lx : int;
  mutable d_ly : int;
  mutable d_snap : bool;
}

let run sc events =
  let l0 = layout sc (Hashtbl.create 8) in
  let hits = List.map (fun (x, y) ->
      Printf.sprintf "H %d %d %s" x y (hit_test sc l0 x y sc.sc_state sc.sc_menu)) sc.sc_hits in
  let active = ref sc.sc_active in
  let state = ref sc.sc_state in
  let tab = ref sc.sc_active_tab in
  let menu = ref sc.sc_menu in
  let ratios = Hashtbl.create 8 in
  List.iter (fun s -> Hashtbl.replace ratios s.s_id s.s_ratio) l0.l_splits;
  let ops = ref [] in
  let add o = ops := o :: !ops in
  let drag = ref (None : drag option) in
  let hover = ref (None : string option) in
  let w = sc.sc_w in
  let cur () = layout sc ratios in
  let toggle_max () =
    if !state = "maximized" then begin state := "normal"; add "restore" end
    else begin state := "maximized"; add "maximize" end in
  List.iter (fun e ->
      let x = read_int_def e.e_a and y = read_int_def e.e_b in
      match e.e_type with
      | "down" ->
          let tok0 = hit_test sc (cur ()) x y !state !menu in
          if !active = 0 then begin active := 1; add "activate" end;
          let tok =
            if !menu <> 0 && not (starts_with "menu" tok0) then begin
              menu := 0; add "menu.close"; hit_test sc (cur ()) x y !state !menu
            end else tok0 in
          if tok = "caption" || tok = "tabstrip" then begin
            drag := Some { d_mode = "move"; d_edge = ""; d_sid = 0; d_lx = x; d_ly = y; d_snap = false };
            add "drag.start move"
          end else if starts_with "resize." tok then begin
            let edge = String.sub tok 7 (String.length tok - 7) in
            drag := Some { d_mode = "resize"; d_edge = edge; d_sid = 0; d_lx = x; d_ly = y; d_snap = false };
            add ("resize.start " ^ edge)
          end else if tok = "button.min" then begin state := "minimized"; add "minimize" end
          else if tok = "button.max" then toggle_max ()
          else if tok = "button.close" then add "close"
          else if starts_with "tabclose." tok then begin
            let i = read_int_def (String.sub tok 9 (String.length tok - 9)) in
            add (Printf.sprintf "close-tab %d" i);
            sc.sc_tabs <- List.filteri (fun k _ -> k <> i) sc.sc_tabs;
            tab := clamp !tab 0 (max 0 (List.length sc.sc_tabs - 1));
            if sc.sc_tabs = [] then add "close"
          end
          else if starts_with "tab." tok then begin
            tab := read_int_def (String.sub tok 4 (String.length tok - 4));
            add (Printf.sprintf "activate-tab %d" !tab)
          end
          else if starts_with "splitter." tok then begin
            let sid = read_int_def (String.sub tok 9 (String.length tok - 9)) in
            drag := Some { d_mode = "splitter"; d_edge = ""; d_sid = sid; d_lx = x; d_ly = y; d_snap = false };
            add (Printf.sprintf "splitter.start %d" sid)
          end
          else if starts_with "panelheader." tok then
            add ("panel.drag " ^ String.sub tok 12 (String.length tok - 12))
          else if starts_with "menu." tok then begin
            add ("menu.command " ^ String.sub tok 5 (String.length tok - 5));
            menu := 0
          end
      | "move" ->
          (match !drag with
           | Some d when d.d_mode = "move" ->
               let dx = x - d.d_lx and dy = y - d.d_ly in
               d.d_lx <- x; d.d_ly <- y;
               add (Printf.sprintf "window.move %d %d" dx dy);
               if not d.d_snap then begin
                 if y <= 6 then begin add "snap.top"; d.d_snap <- true end
                 else if x <= 6 then begin add "snap.left"; d.d_snap <- true end
                 else if x >= w - 6 then begin add "snap.right"; d.d_snap <- true end
               end
           | Some d when d.d_mode = "resize" ->
               let dx = x - d.d_lx and dy = y - d.d_ly in
               d.d_lx <- x; d.d_ly <- y;
               add (Printf.sprintf "resize %s %d %d" d.d_edge dx dy)
           | Some d when d.d_mode = "splitter" ->
               let lc = cur () in
               (match List.find_opt (fun s -> s.s_id = d.d_sid) lc.l_splits with
                | Some sp ->
                    let pos = if sp.s_axis = 'h' then x - sp.s_rect.r_x else y - sp.s_rect.r_y in
                    let ratio = clamp ((1000 * pos + sp.s_avail / 2) / sp.s_avail) 200 800 in
                    Hashtbl.replace ratios d.d_sid ratio;
                    add (Printf.sprintf "splitter %d %d" d.d_sid ratio)
                | None -> ())
           | _ ->
               let tok = hit_test sc (cur ()) x y !state !menu in
               if !hover <> Some tok then begin hover := Some tok; add ("hover " ^ tok) end)
      | "up" ->
          (match !drag with
           | Some d ->
               add ((if d.d_mode = "move" then "drag" else d.d_mode) ^ ".end");
               drag := None
           | None -> ())
      | "dbl" ->
          let tok = hit_test sc (cur ()) x y !state !menu in
          if tok = "caption" || tok = "tabstrip" then toggle_max ()
      | "key" ->
          if e.e_a = "Escape" && !menu <> 0 then begin menu := 0; add "menu.close" end
          else if e.e_a = "F11" then toggle_max ()
      | _ -> ()) events;
  let l = cur () in
  let l_lines = List.map (fun r ->
      Printf.sprintf "L %s %s %d %d %d %d" r.r_id r.r_role r.r_x r.r_y r.r_w r.r_h) l.l_rects in
  let o_lines = List.rev_map (fun o -> "O " ^ o) !ops in
  let rat =
    if l.l_splits = [] then "-"
    else String.concat ";" (List.map (fun s ->
        let v = match Hashtbl.find_opt ratios s.s_id with Some v -> v | None -> s.s_ratio in
        Printf.sprintf "%d:%d" s.s_id v) l.l_splits) in
  let s_line = Printf.sprintf "S active=%d state=%s tab=%d menu=%d ratios=%s"
      !active !state !tab !menu rat in
  l_lines @ hits @ o_lines @ [ s_line ]

let canonical sc events lang =
  String.concat "\n" (("BWRE/1 " ^ lang) :: run sc events @ [ "END" ]) ^ "\n"

(* ---------- CLI ---------- *)

let read_file p =
  let ic = open_in_bin p in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic;
  s

let () =
  let scene_path = ref None and events_path = ref None and lang = ref "ocaml" in
  let args = Array.to_list Sys.argv in
  let rec scan = function
    | "--scene" :: p :: rest -> scene_path := Some p; scan rest
    | "--events" :: p :: rest -> events_path := Some p; scan rest
    | "--lang" :: p :: rest -> lang := p; scan rest
    | _ :: rest -> scan rest
    | [] -> ()
  in
  scan args;
  match !scene_path with
  | None ->
      prerr_endline "usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]";
      exit 2
  | Some p ->
      let sc = parse_scene (read_file p) in
      let evs = match !events_path with Some q -> parse_events (read_file q) | None -> [] in
      print_string (canonical sc evs !lang)
