source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
read_current_odb
set scripts [file dirname [info script]]
source [file join $scripts electrical_repair.tcl]
puts "Pre-sized [duet::apply_feedback [file join $scripts route_feedback.tsv]] extracted drivers before placement"
write_views
