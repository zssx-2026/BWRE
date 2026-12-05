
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