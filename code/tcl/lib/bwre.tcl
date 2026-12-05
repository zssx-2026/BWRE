# BWRE/1 Tcl 8.6 library - mirrors spec/reference/engine.mjs semantics.
# BWRE/1 — Built-in Window Rendering Engine, Tcl 8.6 port.
#
# Library API (pure procedures, no I/O):
#   bwre::parse_scene text         -> scene dict
#   bwre::parse_events text        -> list of event dicts {type a b}
#   bwre::layout scene ?ratios?    -> {rects splits}
#   bwre::hit_test scene L x y ?state menu? -> token
#   bwre::run scene events         -> {lines state ratios}
#   bwre::canonical scene events id -> exact conformance text
#
# Integer-only: permille ratios (0.72 -> 720); child extent =
# (avail*ratio+500)/1000 with integer division. Dock tree is stored in flat
# arrays keyed by node index, mirroring the reference stack algorithm.

namespace eval bwre {
    variable MIN_CHILD 120
    variable RESIZE 6
    variable ntype {}; variable naxis {}; variable nratio {}; variable nname {}
    array set nkids {}
}

proc bwre::clamp {v lo hi} { expr {$v < $lo ? $lo : ($v > $hi ? $hi : $v)} }

proc bwre::permille {spec} {
    set s [string trim $spec]
    set neg 0
    if {[string index $s 0] eq "-"} { set neg 1; set s [string range $s 1 end] }
    set dot [string first . $s]
    if {$dot >= 0} {
        set ip [string range $s 0 [expr {$dot-1}]]
        set fp [string range $s [expr {$dot+1}] end]
    } else { set ip $s; set fp "" }
    if {$ip eq ""} { set ip 0 }
    set fp [string range "$fp[string repeat 0 3]" 0 2]
    set v [expr {$ip * 1000 + $fp}]
    if {$neg} { set v [expr {-$v}] }
    return $v
}

proc bwre::isSpace {c} {
    expr {$c eq " " || $c eq "\t" || $c eq "\r" || $c eq "\n" || $c eq "\f" || $c eq "\v"}
}

proc bwre::tokenize {line} {
    set out {}; set i 0; set n [string length $line]
    while {$i < $n} {
        while {$i < $n && [isSpace [string index $line $i]]} { incr i }
        if {$i >= $n} break
        if {[string index $line $i] eq "\""} {
            incr i; set s ""
            while {$i < $n && [string index $line $i] ne "\""} {
                if {[string index $line $i] eq "\\" && $i+1 < $n} {
                    append s [string index $line [expr {$i+1}]]; incr i 2
                } else { append s [string index $line $i]; incr i }
            }
            incr i; lappend out $s
        } else {
            set s ""
            while {$i < $n && ![isSpace [string index $line $i]]} {
                append s [string index $line $i]; incr i
            }
            lappend out $s
        }
    }
    return $out
}

proc bwre::newnode {kind axis ratio name} {
    variable ntype; variable naxis; variable nratio; variable nname; variable nkids
    set i [llength $ntype]
    lappend ntype $kind; lappend naxis $axis; lappend nratio $ratio; lappend nname $name
    return $i
}

proc bwre::parse_scene {text} {
    variable ntype; variable naxis; variable nratio; variable nname; variable nkids
    set ntype {}; set naxis {}; set nratio {}; set nname {}; array set nkids {}
    set sc [dict create id scene w 800 h 600 dpi 1 state normal active 1 title BWRE tabs {} activetab 0 menuopen 0 menuitems {} hits {} dock -1]
    array unset stack
    set hs {}
    foreach raw [split $text "\n"] {
        set line [string trim $raw]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        set t [tokenize $line]
        set k [lindex $t 0]
        if {$k eq "scene"} {
            dict set sc id [lindex $t 1]; dict set sc w [lindex $t 2]; dict set sc h [lindex $t 3]
            dict set sc state [lindex $t 5]; dict set sc active [lindex $t 6]
            if {[llength $t] > 7} { dict set sc title [lrange $t 7 end] }
        } elseif {$k eq "theme"} {
            foreach kv [lrange $t 1 end] {
                set p [string first = $kv]
                if {$p > 0} { dict set sc th_[string range $kv 0 [expr {$p-1}]] [string range $kv [expr {$p+1}] end] }
            }
        } elseif {$k eq "dock"} {
            set depth [lindex $t 1]
            if {[lindex $t 2] eq "panel"} {
                set ni [newnode panel "" 0 [lindex $t 3]]
            } else {
                set ni [newnode split [lindex $t 2] [permille [lindex $t 3]] ""]
            }
            foreach d [lsort -integer [array names stack]] {
                if {$d >= $depth} { unset stack($d) }
            }
            if {$depth == 0} {
                dict set sc dock $ni
            } else {
                set parent $stack([expr {$depth-1}])
                lappend nkids($parent) $ni
            }
            set stack($depth) $ni
        } elseif {$k eq "tabs"} {
            dict set sc tabs [lrange $t 2 end]
        } elseif {$k eq "active"} {
            dict set sc activetab [lindex $t 1]
        } elseif {$k eq "menu"} {
            dict set sc menuopen [lindex $t 1]; dict set sc menuitems [lrange $t 3 end]
        } elseif {$k eq "hits"} {
            set hs {}; dict set sc hits {}
        } elseif {$k eq "hit"} {
            lappend hs [list [lindex $t 1] [lindex $t 2]]; dict set sc hits $hs
        }
    }
    return $sc
}

proc bwre::parse_events {text} {
    set ev {}
    foreach raw [split $text "\n"] {
        set line [string trim $raw]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        set t [tokenize $line]
        lappend ev [dict create type [lindex $t 0] a [lindex $t 1] b [lindex $t 2]]
    }
    return $ev
}

proc bwre::metric {sc key} {
    if {[dict exists $sc th_$key]} { return [dict get $sc th_$key] }
    return $bwre::THEME_DEFAULT($key)
}

array set bwre::THEME_DEFAULT { titleH 40 tabH 32 panelH 28 statusH 24 splitW 6 btnW 46 radius 8 }

proc bwre::_push {id role x y w h} { lappend bwre::_rects [list $id $role $x $y $w $h] }

# walk(sc, node, rect{x y w h}, ratiosDict) - mirrors reference engine walk().
proc bwre::walk {sc node rect ratios} {
    variable ntype; variable naxis; variable nratio; variable nname; variable nkids
    lassign $rect x y w h
    set kind [lindex $ntype $node]
    if {$kind eq "panel"} {
        set name [lindex $nname $node]
        _push panel.$name panel $x $y $w $h
        _push panelheader.$name panelheader $x $y $w [metric $sc panelH]
        return
    }
    set axis [lindex $naxis $node]
    set splitW [metric $sc splitW]
    if {$axis eq "h"} { set avail [expr {$w - $splitW}] } else { set avail [expr {$h - $splitW}] }
    set sid [expr {[llength $bwre::_splits] + 1}]
    set ratio [lindex $nratio $node]
    if {[dict exists $ratios $sid]} { set ratio [dict get $ratios $sid] }
    set a [expr {int(($avail * $ratio + 500) / 1000)}]
    set lo [expr {min($bwre::MIN_CHILD, $avail)}]
    set a [clamp $a $lo [expr {$avail - $lo}]]
    if {$axis eq "h"} {
        set aRect [list $x $y $a $h]
        set sRect [list [expr {$x + $a}] $y $splitW $h]
        set bRect [list [expr {$x + $a + $splitW}] $y [expr {$avail - $a}] $h]
    } else {
        set aRect [list $x $y $w $a]
        set sRect [list $x [expr {$y + $a}] $w $splitW]
        set bRect [list $x [expr {$y + $a + $splitW}] $w [expr {$avail - $a}]]
    }
    lappend bwre::_splits [list $sid $axis $ratio $x $y $w $h $avail $sRect]
    walk $sc [lindex $nkids($node) 0] $aRect $ratios
    _push splitter.$sid splitter [lindex $sRect 0] [lindex $sRect 1] [lindex $sRect 2] [lindex $sRect 3]
    walk $sc [lindex $nkids($node) 1] $bRect $ratios
}

# layout(sc, ratiosDict) -> {rects splits}
proc bwre::layout {sc {ratios {}}} {
    variable _rects; variable _splits
    set bwre::_rects {}; set bwre::_splits {}
    set W [dict get $sc w]; set H [dict get $sc h]
    set titleH [metric $sc titleH]; set tabH [metric $sc tabH]; set btnW [metric $sc btnW]
    set statusH [metric $sc statusH]
    _push frame frame 0 0 $W $H
    _push titlebar titlebar 0 0 $W $titleH
    _push button.min button [expr {$W - 3 * $btnW}] 0 $btnW $titleH
    _push button.max button [expr {$W - 2 * $btnW}] 0 $btnW $titleH
    _push button.close button [expr {$W - $btnW}] 0 $btnW $titleH
    _push tabstrip tabstrip 0 $titleH $W $tabH
    set tabs [dict get $sc tabs]
    set tx 8
    for {set i 0} {$i < [llength $tabs]} {incr i} {
        set label [lindex $tabs $i]
        set tw [clamp [expr {60 + 7 * [string length $label]}] 120 220]
        if {$tx + $tw > $W - 8} { set tw [expr {max(0, $W - 8 - $tx)}] }
        set ty $titleH
        _push tab.$i tab $tx $ty $tw $tabH
        set cx [expr {$tx + $tw - 24}]
        set cy [expr {$ty + int(($tabH - 16) / 2.0)}]
        _push tabclose.$i tabclose $cx $cy 16 16
        incr tx [expr {$tw + 2}]
    }
    _push statusbar statusbar 0 [expr {$H - $statusH}] $W $statusH
    set dy [expr {$titleH + $tabH}]
    set dh [expr {$H - $dy - $statusH}]
    _push docarea docarea 0 $dy $W $dh
    set dock [dict get $sc dock]
    if {$dock >= 0} { walk $sc $dock [list 0 $dy $W $dh] $ratios }
    if {[dict get $sc menuopen]} {
        set items [dict get $sc menuitems]
        set mh 32; set mw 200
        _push menu menu 8 $titleH $mw [expr {$mh * [llength $items]}]
        for {set i 0} {$i < [llength $items]} {incr i} {
            _push menu.$i menuitem 8 [expr {$titleH + $i * $mh}] $mw $mh
        }
    }
    return [list $bwre::_rects $bwre::_splits]
}

proc bwre::_inside {rect x y} {
    if {$rect eq ""} { return 0 }
    if {[llength $rect] == 6} { lassign $rect _id _role rx ry rw rh } else { lassign $rect rx ry rw rh }
    return [expr {$x >= $rx && $y >= $ry && $x < $rx + $rw && $y < $ry + $rh}]
}

proc bwre::_find {rects id} {
    foreach r $rects { if {[lindex $r 0] eq $id} { return $r } }
    return {}
}

# hit_test(sc, rects, splits, x, y, state, menuOpen) -> token
proc bwre::hit_test {sc rects splits x y state menuOpen} {
    set W [dict get $sc w]; set H [dict get $sc h]
    if {$menuOpen} {
        set menu [_find $rects menu]
        if {[_inside $menu $x $y]} {
            set items [dict get $sc menuitems]
            for {set i 0} {$i < [llength $items]} {incr i} {
                set it [_find $rects menu.$i]
                if {[_inside $it $x $y]} { return menu.$i }
            }
            return menu
        }
    }
    if {$state eq "normal"} {
        set e $bwre::RESIZE
        if {$x >= 0 && $x < $W && $y >= 0 && $y < $H} {
            set l [expr {$x < $e}]; set r [expr {$x >= $W - $e}]
            set t [expr {$y < $e}]; set b [expr {$y >= $H - $e}]
            if {$t && $l} { return resize.nw }
            if {$t && $r} { return resize.ne }
            if {$b && $l} { return resize.sw }
            if {$b && $r} { return resize.se }
            if {$t} { return resize.n }
            if {$b} { return resize.s }
            if {$l} { return resize.w }
            if {$r} { return resize.e }
        }
    }
    foreach id {button.close button.max button.min} {
        set r [_find $rects $id]
        if {[_inside $r $x $y]} { return $id }
    }
    set tabs [dict get $sc tabs]
    for {set i 0} {$i < [llength $tabs]} {incr i} {
        set c [_find $rects tabclose.$i]
        if {[_inside $c $x $y]} { return tabclose.$i }
        set t [_find $rects tab.$i]
        if {[_inside $t $x $y]} { return tab.$i }
    }
    foreach s $splits {
        lassign $s sid axis ratio px py pw ph avail sRect
        if {[_inside $sRect $x $y]} { return splitter.$sid }
    }
    foreach r $rects {
        if {[lindex $r 1] eq "panelheader" && [_inside $r $x $y]} {
            return panelheader.[string range [lindex $r 0] 12 end]
        }
    }
    set ts [_find $rects tabstrip]
    if {[_inside $ts $x $y]} { return tabstrip }
    set tb [_find $rects titlebar]
    if {[_inside $tb $x $y]} { return caption }
    set sb [_find $rects statusbar]
    if {[_inside $sb $x $y]} { return statusbar }
    if {$x >= 0 && $y >= 0 && $x < $W && $y < $H} { return client }
    return outside
}

# run(sc, events) -> {lines state tab menu}
proc bwre::run {sc events} {
    set W [dict get $sc w]
    lassign [layout $sc] rects0 splits0
    set hits {}
    foreach h [dict get $sc hits] {
        lassign $h hx hy
        set tok [hit_test $sc $rects0 $splits0 $hx $hy [dict get $sc state] [dict get $sc menuopen]]
        lappend hits [list $hx $hy $tok]
    }
    set active [dict get $sc active]
    set state [dict get $sc state]
    set tab [dict get $sc activetab]
    set menu [dict get $sc menuopen]
    set ratios {}
    foreach s $splits0 { dict set ratios [lindex $s 0] [lindex $s 2] }
    set ops {}
    set drag 0; set dragmode ""; set dragedge ""; set dragsid ""
    set lastx 0; set lasty 0; set snapped 0; set hover ""
    foreach e $events {
        set etype [dict get $e type]
        set x [dict get $e a]; set y [dict get $e b]
        if {$etype eq "down"} {
            lassign [layout $sc $ratios] rects splits
            set tok [hit_test $sc $rects $splits $x $y $state $menu]
            if {!$active} { set active 1; lappend ops activate }
            if {$menu && ![string match menu* $tok]} {
                set menu 0; lappend ops menu.close
                lassign [layout $sc $ratios] rects splits
                set tok [hit_test $sc $rects $splits $x $y $state $menu]
            }
            if {$tok eq "caption" || $tok eq "tabstrip"} {
                set drag 1; set dragmode move; set lastx $x; set lasty $y; set snapped 0; lappend ops "drag.start move"
            } elseif {[string match resize.* $tok]} {
                set drag 1; set dragmode resize; set dragedge [string range $tok 7 end]; set lastx $x; set lasty $y; lappend ops "resize.start $dragedge"
            } elseif {$tok eq "button.min"} {
                set state minimized; lappend ops minimize
            } elseif {$tok eq "button.max"} {
                if {$state eq "maximized"} { set state normal; lappend ops restore } else { set state maximized; lappend ops maximize }
            } elseif {$tok eq "button.close"} {
                lappend ops close
            } elseif {[string match tabclose.* $tok]} {
                set i [expr {[string range $tok 9 end]}]
                lappend ops "close-tab $i"
                set tabs [dict get $sc tabs]
                set nt {}
                for {set k 0} {$k < [llength $tabs]} {incr k} { if {$k != $i} { lappend nt [lindex $tabs $k] } }
                dict set sc tabs $nt
                set tab [clamp $tab 0 [expr {max(0, [llength $nt] - 1)}]]
                if {[llength $nt] == 0} { lappend ops close }
            } elseif {[string match tab.* $tok]} {
                set tab [expr {[string range $tok 4 end]}]; lappend ops "activate-tab $tab"
            } elseif {[string match splitter.* $tok]} {
                set dragsid [string range $tok 9 end]
                set drag 1; set dragmode splitter; set lastx $x; set lasty $y; lappend ops "splitter.start $dragsid"
            } elseif {[string match panelheader.* $tok]} {
                lappend ops "panel.drag [string range $tok 12 end]"
            } elseif {[string match menu.* $tok]} {
                lappend ops "menu.command [string range $tok 5 end]"; set menu 0
            }
        } elseif {$etype eq "move"} {
            if {$drag && $dragmode eq "move"} {
                set dx [expr {$x - $lastx}]; set dy [expr {$y - $lasty}]
                set lastx $x; set lasty $y
                lappend ops "window.move $dx $dy"
                if {!$snapped} {
                    if {$y <= 6} { lappend ops snap.top; set snapped 1 } elseif {$x <= 6} { lappend ops snap.left; set snapped 1 } elseif {$x >= $W - 6} { lappend ops snap.right; set snapped 1 }
                }
            } elseif {$drag && $dragmode eq "resize"} {
                set dx [expr {$x - $lastx}]; set dy [expr {$y - $lasty}]
                set lastx $x; set lasty $y
                lappend ops "resize $dragedge $dx $dy"
            } elseif {$drag && $dragmode eq "splitter"} {
                lassign [layout $sc $ratios] rects splits
                foreach s $splits {
                    if {[lindex $s 0] eq $dragsid} {
                        lassign $s sid axis ratio px py pw ph avail sRect
                        if {$axis eq "h"} { set pos [expr {$x - $px}] } else { set pos [expr {$y - $py}] }
                        set ratio [expr {int(floor((1000 * $pos + floor($avail / 2.0)) / $avail))}]
                        set ratio [clamp $ratio 200 800]
                        set ratio [expr {int($ratio)}]
                        dict set ratios $sid $ratio
                        lappend ops "splitter $sid $ratio"
                    }
                }
            } else {
                lassign [layout $sc $ratios] rects splits
                set tok [hit_test $sc $rects $splits $x $y $state $menu]
                if {$tok ne $hover} { set hover $tok; lappend ops "hover $tok" }
            }
        } elseif {$etype eq "up"} {
            if {$drag} {
                if {$dragmode eq "move"} { lappend ops drag.end } else { lappend ops "$dragmode.end" }
                set drag 0
            }
        } elseif {$etype eq "dbl"} {
            lassign [layout $sc $ratios] rects splits
            set tok [hit_test $sc $rects $splits $x $y $state $menu]
            if {$tok eq "caption" || $tok eq "tabstrip"} {
                if {$state eq "maximized"} { set state normal; lappend ops restore } else { set state maximized; lappend ops maximize }
            }
        } elseif {$etype eq "key"} {
            set k [dict get $e a]
            if {$k eq "Escape" && $menu} {
                set menu 0
                lappend ops menu.close
            } elseif {$k eq "F11"} {
                if {$state eq "maximized"} { set state normal; lappend ops restore } else { set state maximized; lappend ops maximize }
            }
        }
    }
    lassign [layout $sc $ratios] rects splits
    set lines {}
    foreach r $rects {
        lappend lines "L [lindex $r 0] [lindex $r 1] [lindex $r 2] [lindex $r 3] [lindex $r 4] [lindex $r 5]"
    }
    foreach h $hits { lappend lines "H [lindex $h 0] [lindex $h 1] [lindex $h 2]" }
    foreach o $ops { lappend lines "O $o" }
    set rat ""; set first 1
    foreach s $splits {
        set sid [lindex $s 0]
        if {[dict exists $ratios $sid]} { set v [dict get $ratios $sid] } else { set v [lindex $s 2] }
        if {$first} { set rat "$sid:$v"; set first 0 } else { append rat ";$sid:$v" }
    }
    if {$rat eq ""} { set rat "-" }
    lappend lines "S active=$active state=$state tab=$tab menu=$menu ratios=$rat"
    return [list $lines $state $tab $menu]
}

proc bwre::canonical {sc events {lang tcl}} {
    lassign [run $sc $events] lines state tab menu
    set out [linsert $lines 0 "[set bwre::SPEC] $lang"]
    lappend out END
    return [join $out "\n"]\n
}

set bwre::SPEC BWRE/1
