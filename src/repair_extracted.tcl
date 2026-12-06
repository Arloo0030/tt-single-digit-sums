source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
read_current_odb
set_propagated_clock [all_clocks]
set_thread_count 4
set block [ord::get_db_block]
set scripts [file dirname [info script]]
source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
set serial 0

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
    set old_wire [$net getWire]
    if {$old_wire ne "NULL"} {odb::dbWire_destroy $old_wire}
    set box [$driver getBBox]
    set lib [[$driver getMaster] getLib]
    set sinks [lsort -integer -index 0 $sinks]
    for {set i 0} {$i < [llength $sinks]} {incr i 4} {
        set group [lrange $sinks $i [expr {$i+3}]]
        set kind [expr {[llength $group] <= 2 ? "buf_2" : "buf_4"}]
        if {[$net getSigType] eq "CLOCK"} {set kind clkbuf_4}
        set master [$lib findMaster gf180mcu_fd_sc_mcu7t5v0__${kind}]
        set tag oled_local_[incr serial]
        set inst [odb::dbInst_create $block $master $tag]
        set branch [odb::dbNet_create $block ${tag}_net]
        $branch setSigType [$net getSigType]
        $inst setLocation [$box xMin] [$box yMin]
        $inst setPlacementStatus PLACED
        [$inst findITerm I] connect $net
        [$inst findITerm Z] connect $branch
        foreach entry $group {
            set term [lindex $entry 1]
            $term disconnect
            $term connect $branch
        }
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
    set fixed {}
    foreach inst [$block getInsts] {
        if {[$inst getPlacementStatus] eq "PLACED"} {
            $inst setPlacementStatus FIRM
            lappend fixed $inst
        }
    }
    set count 0
    foreach name [lsort [dict keys $targets]] {
        incr count [isolate_wire $block [$block findNet $name] serial]
    }
    if {$count} {
        global_connect
        detailed_placement
        check_placement
    }
    foreach inst $fixed {$inst setPlacementStatus PLACED}
    if {!$count} {break}
    source $::env(SCRIPTS_DIR)/openroad/common/set_routing_layers.tcl
    pin_access
    source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
    set drc [file join $::env(STEP_DIR) local-$pass.drc]
    detailed_route -droute_end_iter 64 -or_seed 42 -verbose 1 -output_drc $drc
    if {[file size $drc] || ![design_is_routed]} {error "Local reroute failed DRC or connectivity"}
}
write_views
