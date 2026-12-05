source code/tcl/lib/bwre.tcl
set sc [bwre::parse_scene [exec cat spec/scenes/editor.scene]]
lassign [bwre::layout $sc] rects splits
foreach r $rects { puts "RECT [lindex $r 0] [lindex $r 1] [lindex $r 2] [lindex $r 3] [lindex $r 4] [lindex $r 5]" }
foreach s $splits { puts "SPLIT $s" }
puts "H 640 20 -> [bwre::hit_test $sc $rects $splits 640 20 normal 0]"
puts "H 4 4 -> [bwre::hit_test $sc $rects $splits 4 4 normal 0]"