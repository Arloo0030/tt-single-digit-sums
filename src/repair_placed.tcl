source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
source $::env(SCRIPTS_DIR)/openroad/common/resizer.tcl
source [file join [file dirname [info script]] electrical_repair.tcl]
read_current_odb
unset_propagated_clock [all_clocks]
set_dont_touch_objects
source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
estimate_parasitics -placement
if {$::env(DESIGN_REPAIR_BUFFER_INPUT_PORTS)} {
    buffer_ports -inputs -buffer_cell [lindex [split $::env(SYNTH_BUFFER_CELL) /] 0]
}
if {$::env(DESIGN_REPAIR_TIE_FANOUT)} {
    repair_tie_fanout -separation $::env(DESIGN_REPAIR_TIE_SEPARATION) $::env(SYNTH_TIELO_CELL)
    repair_tie_fanout -separation $::env(DESIGN_REPAIR_TIE_SEPARATION) $::env(SYNTH_TIEHI_CELL)
}
duet::repair prects
global_placement -density 0.97 -routability_driven
source [file join [file dirname [info script]] functional_regions.tcl]
duet_regions [ord::get_db_block]
duet_pack_rows [ord::get_db_block] [file dirname [info script]]
source $::env(SCRIPTS_DIR)/openroad/common/dpl.tcl
unset_dont_touch_objects
estimate_parasitics -placement
write_views
