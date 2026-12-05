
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