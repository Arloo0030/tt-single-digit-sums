# Keep the pinned CTS flow and all its output checks. Spread the newly inserted
# clock buffers with the signal cells before the standard legalizer runs.
rename detailed_placement duet_native_detailed_placement
proc detailed_placement {args} {
    global_placement -density 0.88 -routability_driven
    duet_native_detailed_placement {*}$args
}
source $::env(SCRIPTS_DIR)/openroad/cts.tcl
