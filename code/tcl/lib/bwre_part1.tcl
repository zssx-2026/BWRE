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