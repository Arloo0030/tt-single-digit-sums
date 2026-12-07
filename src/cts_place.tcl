# Preserve post-GPL coordinates as legalization targets, including the clock
# buffers positioned by CTS. A second global placement would move clock sinks.
rename detailed_placement duet_native_detailed_placement
source [file join [file dirname [info script]] functional_regions.tcl]
set duet_scripts [file dirname [info script]]
proc detailed_placement {args} {
    duet_regions [ord::get_db_block]
    duet_pack_rows [ord::get_db_block] $::duet_scripts
    duet_native_detailed_placement {*}$args
}
source $::env(SCRIPTS_DIR)/openroad/cts.tcl
