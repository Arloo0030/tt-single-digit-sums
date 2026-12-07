source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
read_current_odb
set_propagated_clock [all_clocks]
set_thread_count 4
set block [ord::get_db_block]
set scripts [file dirname [info script]]
source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
set serial 0
source [file join $scripts eco_sites.tcl]
write_views

proc isolate_wire {block net serial_var} {
    upvar 1 $serial_var serial
    set driver ""; set sinks {}
    foreach t [$net getITerms] {
        if {[$t getIoType] eq "OUTPUT"} {set driver [$t getInst]}
        if {[$t getIoType] eq "INPUT"} {
            lappend sinks [list [[[$t getInst] getBBox] xMin] $t]
        }
    }
    if {$driver eq "" || ![llength $sinks]} {return 0}
    set box [$driver getBBox]
    set lib [[$driver getMaster] getLib]
    set kind [expr {[llength $sinks] <= 4 ? "buf_4" : "buf_8"}]
    if {[$net getSigType] eq "CLOCK"} {set kind clkbuf_8}
    set master [$lib findMaster gf180mcu_fd_sc_mcu7t5v0__${kind}]
    set pos [eco_sites::take $master [$box xMin] [$box yMin] [expr {45*[$block getDbUnitsPerMicron]}]]
    if {![llength $pos]} {return 0}
    lassign $pos x y orient
    set old_wire [$net getWire]
    if {$old_wire ne "NULL"} {odb::dbWire_destroy $old_wire}
    set tag oled_local_[incr serial]
    set inst [odb::dbInst_create $block $master $tag]
    set branch [odb::dbNet_create $block ${tag}_net]
    $branch setSigType [$net getSigType]
    $inst setOrient $orient
    $inst setLocation $x $y
    $inst setPlacementStatus PLACED
    [$inst findITerm I] connect $net
    [$inst findITerm Z] connect $branch
    foreach entry $sinks {
        set term [lindex $entry 1]
        $term disconnect
        $term connect $branch
    }
    return 1
}

# The margin absorbs the small extraction difference after final filler insertion.
set_max_transition 2.84 [current_design]
set_max_capacitance 0.19 [current_design]
for {set pass 0} {$pass <= 6} {incr pass} {
    # After the first repair, leave short verified branches in place once
    # they have at least 0.05 ns of margin to the 3.00 ns GF180 limit.
    if {$pass == 1} {set_max_transition 2.95 [current_design]}
    set ::env(OLED_MEASURE_DEF) [file join $::env(STEP_DIR) measure.def]
    set ::env(OLED_MEASURE_SPEF) [file join $::env(STEP_DIR) measure.spef]
    write_def $::env(OLED_MEASURE_DEF)
    set rc_log [file join $::env(STEP_DIR) extract-$pass.log]
    exec [info nameofexecutable] -no_init -exit [file join $scripts measure_wires.tcl] > $rc_log 2>@1
    read_spef $::env(OLED_MEASURE_SPEF)
    set report [file join $::env(STEP_DIR) extracted-$pass.rpt]
    report_check_types -max_slew -max_capacitance -max_fanout -violators -digits 5 > $report
    set f [open $report]; set lines [split [read $f] "\n"]; close $f
    set targets [dict create]
    foreach line $lines {
        if {![regexp {^\s*(\S+)/(\S+)\s+\S+\s+\S+\s+\S+\s+\(VIOLATED\)} $line -> cell pin]} {continue}
        set inst [$block findInst $cell]
        if {$inst eq "NULL"} {continue}
        set term [$inst findITerm $pin]
        if {$term ne "NULL"} {dict set targets [[$term getNet] getName] 1}
    }
    puts "Detailed-route electrical pass $pass: [dict size $targets] target nets"
    if {![dict size $targets] || $pass == 6} {break}
    eco_sites::init $block
    set count 0
    foreach name [dict keys $targets] {
        if {$count>=96} {break}
        set net [$block findNet $name]
        if {[string match "oled_local_*" $name]} {continue}
        incr count [isolate_wire $block $net serial]
    }
    if {$count} {
        global_connect
        check_placement
    }
    if {!$count} {break}
    source $::env(SCRIPTS_DIR)/openroad/common/set_routing_layers.tcl
    pin_access
    source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
    set drc [file join $::env(STEP_DIR) local-$pass.drc]
    detailed_route -droute_end_iter 64 -or_seed 42 -verbose 1 -output_drc $drc
    if {[file size $drc] || ![design_is_routed]} {
        puts "Local reroute left markers; retaining the last DRC-clean views for final extraction."
        return
    }
    write_views
}
write_views
