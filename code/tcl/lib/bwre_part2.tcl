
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