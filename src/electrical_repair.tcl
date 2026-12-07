# Size only drivers on transition-violating nets. Split heavily loaded nets in
# physical order so that the local branches stay short.
namespace eval duet { variable seq 0 }
proc duet::violating_nets {block} {
    set path [file join /tmp duet-slew-[pid].rpt]
    report_check_types -max_slew -violators -digits 6 > $path
    set f [open $path]; set data [read $f]; close $f; file delete $path
    set nets [dict create]
    foreach line [split $data "\n"] {
        if {![regexp {^\s*(\S+)/(\S+)\s+[0-9.]+\s+([0-9.]+)\s+-[0-9.]+\s+\(VIOLATED\)} $line - cell pin slew]} {continue}
        set inst [$block findInst $cell]
        if {$inst eq "NULL"} {continue}
        set term [$inst findITerm $pin]
        if {$term eq "NULL"} {continue}
        set name [[$term getNet] getName]
        if {![dict exists $nets $name] || $slew>[dict get $nets $name]} {dict set nets $name $slew}
    }
    set scores {}
    dict for {name worst} $nets {lappend scores [list $worst $name]}
    set ordered {}
    foreach item [lsort -real -decreasing -index 0 $scores] {lappend ordered [lindex $item 1]}
    return $ordered
}
proc duet::endpoints {net} {
    set driver ""; set sinks {}
    foreach t [$net getITerms] {
        if {[$t getIoType] eq "OUTPUT"} {set driver [$t getInst]}
        if {[$t getIoType] eq "INPUT"} {
            set b [[$t getInst] getBBox]
            lappend sinks [list [$b xMin] [$b yMin] $t]
        }
    }
    return [list $driver $sinks]
}
proc duet::buffer {block net driver cluster phase bias {tag ""}} {
    variable seq
    set x 0; set y 0
    foreach p $cluster {incr x [lindex $p 0]; incr y [lindex $p 1]}
    set box [$driver getBBox]; set count [llength $cluster]
    set x [expr {($x/$count+$bias*[$box xMin])/($bias+1)}]
    set y [expr {($y/$count+$bias*[$box yMin])/($bias+1)}]
    set master [[[$driver getMaster] getLib] findMaster gf180mcu_fd_sc_mcu7t5v0__buf_4]
    if {$tag eq ""} {set tag duet_${phase}_[incr seq]}
    set inst [odb::dbInst_create $block $master ${tag}_buf]
    set branch [odb::dbNet_create $block ${tag}_net]
    $branch setSigType [$net getSigType]
    $inst setLocation $x $y
    $inst setPlacementStatus PLACED
    [$inst findITerm I] connect $net
    [$inst findITerm Z] connect $branch
    foreach p $cluster {set t [lindex $p 2]; $t disconnect; $t connect $branch}
}
proc duet::partition {block net driver sinks phase} {
    set xs [lsort -integer -index 0 $sinks]; set ys [lsort -integer -index 1 $sinks]
    set dx [expr {[lindex $xs end 0]-[lindex $xs 0 0]}]
    set dy [expr {[lindex $ys end 1]-[lindex $ys 0 1]}]
    set sorted [expr {$dx>=$dy?$xs:$ys}]
    # Each branch replaces its sinks with one load on the original driver.
    # Keep nearby sinks direct while meeting the actual ten-load limit.
    set branches [expr {int(ceil(([llength $sinks]-10)/7.0))}]
    set take [expr {min(8*$branches,[llength $sorted])}]
    set box [$driver getBBox]
    if {$dx >= $dy} {set axis 0; set coord [$box xMin]} else {set axis 1; set coord [$box yMin]}
    if {abs([lindex $sorted 0 $axis]-$coord)>abs([lindex $sorted end $axis]-$coord)} {
        set sorted [lreverse $sorted]
    }
    set branch_sinks [lrange $sorted end-[expr {$take-1}] end]
    for {set i 0} {$i<$take} {incr i 8} {
        buffer $block $net $driver [lrange $branch_sinks $i $i+7] $phase 0
    }
}
proc duet::repair {phase} {
    set block [ord::get_db_block]
    # The second pass catches a new trunk driving more than eight branches.
    for {set pass 0} {$pass<2} {incr pass} {
        foreach net [$block getNets] {
            if {[$net getSigType] ni {SIGNAL CLOCK}} {continue}
            lassign [endpoints $net] driver sinks
            if {$driver eq "" || [llength $sinks]<=10} {continue}
            partition $block $net $driver $sinks $phase
        }
    }
    estimate_parasitics -placement
    # Size drivers after routing estimates are available.
    global_connect
}
proc duet::size_and_repeat {block phase} {
    set total 0
    set core [$block getCoreArea]
    # Reserve routing room. Use actual extracted reports for subsequent ECOs.
    set remaining [expr {0.008*[$core dx]*[$core dy]}]
    foreach net [violating_nets $block] {
        lassign [endpoints [$block findNet $net]] driver sinks
        if {$driver eq ""} {continue}
        set old [$driver getMaster]
        if {![regexp {^(.+)_([0-9]+)$} [$old getName] - family strength]} {continue}
        foreach candidate {2 3 4 6 8 12 16 20} {
            if {$candidate<=$strength} {continue}
            set next [[$old getLib] findMaster "${family}_$candidate"]
            if {$next eq "NULL"} {continue}
            set extra [expr {([$next getWidth]-[$old getWidth])*[$old getHeight]}]
            if {$extra<=$remaining && [$driver swapMaster $next]} {
                set remaining [expr {$remaining-$extra}]
                incr total
            }
            break
        }
    }
    return $total
}
proc duet::apply_feedback {file} {
    set block [ord::get_db_block]; set f [open $file]; set changed 0
    foreach row [split [read $f] "\n"] {
        if {$row eq "" || [string match "#*" $row]} {continue}
        lassign [split $row "\t"] op name requested
        if {![regexp {^(.*)_([0-9]+)$} $requested - fam wanted]} {error "Invalid master $requested"}
        if {$op eq "size"} {
            set inst [$block findInst $name]
            if {$inst eq "NULL"} {continue}
            set old [$inst getMaster]
            if {![regexp {^(.*)_([0-9]+)$} [$old getName] - current drive] || $current ne $fam || $drive >= $wanted} {continue}
            set master [[$old getLib] findMaster $requested]
            if {$master eq "NULL" || ![$inst swapMaster $master]} {error "Cannot resize $name"}
            incr changed
        } elseif {$op eq "split"} {
            set net [$block findNet $name]
            if {$net eq "NULL"} {continue}
            lassign [endpoints $net] driver sinks
            if {$driver eq "" || ![llength $sinks]} {continue}
            set old [[$driver getMaster] getName]
            if {![string match "${fam}_*" $old]} {continue}
            set group 0; set sinks [lsort -integer -index 0 $sinks]
            for {set i 0} {$i<[llength $sinks]} {incr i 4} {
                set tag [format duet_feedback_%08x_%d [zlib crc32 $name] [incr group]]
                buffer $block $net $driver [lrange $sinks $i $i+3] feedback 3 $tag
                incr changed
            }
        } else {error "Unknown feedback operation $op"}
    }
    close $f
    return $changed
}
