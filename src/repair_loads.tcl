# Use slow-corner global-route RC to select drivers before detailed routing.
source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
read_current_odb
set_propagated_clock [all_clocks]
source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
set block [ord::get_db_block]
set serial 0

proc endpoints {net} {
    set driver ""; set sinks {}
    foreach term [$net getITerms] {
        if {[$term getIoType] eq "OUTPUT"} {set driver [$term getInst]}
        if {[$term getIoType] ne "INPUT"} {continue}
        set bbox [[$term getInst] getBBox]
        lappend sinks [list [$bbox xMin] [$bbox yMin] $term]
    }
    return [list $driver $sinks]
}

proc add_branch {net driver sinks is_clock} {
    global block serial
    set library [[$driver getMaster] getLib]
    set kind [expr {$is_clock ? "clkbuf_4" : "buf_4"}]
    set master [$library findMaster gf180mcu_fd_sc_mcu7t5v0__${kind}]
    set name oled_repeater_[incr serial]
    set buffer [odb::dbInst_create $block $master $name]
    set child [odb::dbNet_create $block ${name}_net]
    $child setSigType [$net getSigType]
    set box [$driver getBBox]
    set x 0; set y 0
    foreach sink $sinks {incr x [lindex $sink 0]; incr y [lindex $sink 1]}
    set n [llength $sinks]
    # Center clock clusters. Place a signal repeater near its weak driver.
    set weight [expr {$is_clock ? 1 : 4}]
    $buffer setLocation [expr {($weight*[$box xMin]+$x/$n)/($weight+1)}] [expr {($weight*[$box yMin]+$y/$n)/($weight+1)}]
    $buffer setPlacementStatus PLACED
    [$buffer findITerm I] connect $net
    [$buffer findITerm Z] connect $child
    foreach sink $sinks {
        set pin [lindex $sink 2]
        $pin disconnect
        $pin connect $child
    }
}

proc resize_driver {inst target} {
    set master [[$inst getMaster] getLib]
    set cell [$master findMaster $target]
    if {$cell eq "NULL"} {return 0}
    if {![$inst swapMaster $cell]} {error "Cannot replace [$inst getName] with $target"}
    return 1
}

# Delay buffers used by the fanout repair have the same I/Z interface as BUF.
# Hold-repair delay cells keep their original delay.
foreach inst [$block getInsts] {
    if {[string match "fanout*" [$inst getName]] &&
        [[$inst getMaster] getName] eq "gf180mcu_fd_sc_mcu7t5v0__dlyb_1"} {
        resize_driver $inst gf180mcu_fd_sc_mcu7t5v0__buf_4
    }
}
foreach net [$block getNets] {
    if {[$net getSigType] ni {CLOCK SIGNAL}} {continue}
    lassign [endpoints $net] driver sinks
    if {$driver eq "" || [llength $sinks] <= 8} {continue}
    if {![string match "*__clkbuf_*" [[$driver getMaster] getName]]} {continue}
    set sorted [lsort -integer -index 0 $sinks]
    for {set i 0} {$i < [llength $sorted]} {incr i 4} {
        add_branch $net $driver [lrange $sorted $i [expr {$i+3}]] 1
    }
}

proc repair_route {} {
    global block
    global_connect
    source $::env(SCRIPTS_DIR)/openroad/common/dpl.tcl
    source $::env(SCRIPTS_DIR)/openroad/common/grt.tcl
    estimate_parasitics -global_routing
}

set_max_transition 2.15 [current_design]
for {set pass 0} {$pass < 6} {incr pass} {
    repair_route
    set report [file join $::env(STEP_DIR) slew-$pass.rpt]
    report_check_types -max_slew -violators -digits 5 > $report
    set f [open $report]; set lines [split [read $f] "\n"]; close $f
    set nets [dict create]
    foreach line $lines {
        if {![regexp {^\s*(\S+)/(\S+)\s+\S+\s+\S+\s+\S+\s+\(VIOLATED\)} $line -> name pin]} {continue}
        set inst [$block findInst $name]
        if {$inst eq "NULL"} {continue}
        set term [$inst findITerm $pin]
        if {$term ne "NULL"} {dict set nets [[$term getNet] getName] 1}
    }
    puts "OLED repair pass $pass: [dict size $nets] nets above routing target"
    if {![dict size $nets]} {break}
    set changed 0
    foreach name [lsort [dict keys $nets]] {
        set net [$block findNet $name]
        lassign [endpoints $net] driver sinks
        if {$driver eq "" || ![llength $sinks]} {continue}
        if {![regexp {^(.+)_([0-9]+)$} [[$driver getMaster] getName] -> family strength]} {continue}
        set resized 0
        foreach size {2 4 8 12 16 20} {
            if {$size > $strength && [resize_driver $driver ${family}_$size]} {set resized 1; break}
        }
        if {!$resized} {
            if {[string match "oled_repeater_*" [$driver getName]]} {continue}
            add_branch $net $driver $sinks [string match "*__clkbuf" $family]
        }
        incr changed
    }
    if {!$changed} {break}
    if {$pass == 5} {repair_route}
}
# Global-route RC misses some detailed-route loads. Apply extracted minimum
# sizes only when both the instance and its logic family still match.
set sizes [open [file join [file dirname [info script]] routed_loads.tsv]]
set applied 0
foreach line [split [read $sizes] "\n"] {
    if {$line eq "" || [string match "#*" $line]} {continue}
    lassign $line name family minimum isolate
    set inst [$block findInst $name]
    if {$inst eq "NULL"} {continue}
    set stem gf180mcu_fd_sc_mcu7t5v0__${family}
    if {![regexp {^(.*)_([0-9]+)$} [[$inst getMaster] getName] -> current size]} {continue}
    if {$current eq $stem && $size < $minimum} {
        incr applied [resize_driver $inst ${stem}_$minimum]
    }
    if {$current eq $stem && $isolate eq "split"} {
        foreach term [$inst getITerms] {
            if {[$term getIoType] ne "OUTPUT"} {continue}
            set net [$term getNet]
            lassign [endpoints $net] driver sinks
            set sinks [lsort -integer -index 0 $sinks]
            for {set i 0} {$i < [llength $sinks]} {incr i 4} {
                add_branch $net $driver [lrange $sinks $i [expr {$i+3}]] [expr {$family eq "clkbuf"}]
                incr applied
            }
        }
    }
}
close $sizes
puts "Applied $applied extracted driver size corrections"
if {$applied} {repair_route}
write_views
