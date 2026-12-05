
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