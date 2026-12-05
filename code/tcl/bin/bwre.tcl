#!/usr/bin/env tclsh
# BWRE/1 Tcl CLI — reads a scene + optional events, prints canonical text.
package require Tcl 8.5

set here [file dirname [info script]]
source [file join $here .. lib bwre.tcl]

set scenePath ""; set eventsPath ""; set lang tcl
set n [llength $argv]
for {set i 0} {$i < $n} {incr i} {
    set a [lindex $argv $i]
    switch -- $a {
        --scene { incr i; set scenePath [lindex $argv $i] }
        --events { incr i; set eventsPath [lindex $argv $i] }
        --lang { incr i; set lang [lindex $argv $i] }
    }
}
if {$scenePath eq ""} {
    puts stderr "usage: bwre.tcl --scene <file> [--events <file>] [--lang tcl]"
    exit 2
}
set ch [open $scenePath r]; set text [read $ch]; close $ch
set sc [bwre::parse_scene $text]
if {$eventsPath ne ""} {
    set ch [open $eventsPath r]; set etext [read $ch]; close $ch
    set ev [bwre::parse_events $etext]
} else {
    set ev {}
}
puts -nonewline [bwre::canonical $sc $ev $lang]