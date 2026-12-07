source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
source $::env(SCRIPTS_DIR)/openroad/common/resizer.tcl
source [file join [file dirname [info script]] electrical_repair.tcl]
read_current_odb
set_propagated_clock [all_clocks]
set_dont_touch_objects
source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
set local_targets [file join [file dirname [info script]] local_eco_nets.txt]
if {[file exists $local_targets]} {
    source [file join [file dirname [info script]] local_eco.tcl]
    duet::local_eco $local_targets
    source $::env(SCRIPTS_DIR)/openroad/common/set_routing_layers.tcl
    pin_access
    source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
} else {
    duet::repair postcts
    source $::env(SCRIPTS_DIR)/openroad/common/dpl.tcl
    unset_dont_touch_objects
    source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
    estimate_parasitics -global_routing
    if {[duet::size_and_repeat [ord::get_db_block] grt]} {
        global_connect
        source $::env(SCRIPTS_DIR)/openroad/common/dpl.tcl
        source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
        estimate_parasitics -global_routing
    }
    set updated [duet::apply_feedback [file join [file dirname [info script]] route_feedback.tsv]]
    puts "Extracted feedback changed $updated drivers/branches."
    if {$updated} {
        global_connect
        detailed_placement -max_displacement {500 100}
        check_placement -verbose
        source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
        estimate_parasitics -global_routing
    }
}
write_views
