# Coordinates in microns, in the GF26f 1x2 template reference frame.
# Shared clocks, timing repeaters and OLED logic use the remaining rows.
proc duet_regions {block} {
    set dbu [$block getDbUnitsPerMicron]
    foreach {name bounds} {
        mcu {4 4 141 321}
        font {215 218 342 321}
        animation {215 4 342 172}
    } {
        set r [odb::dbRegion_create $block ${name}_region]
        $r setRegionType EXCLUSIVE
        lassign $bounds l b h t
        odb::dbBox_create $r [expr {$l*$dbu}] [expr {$b*$dbu}] [expr {$h*$dbu}] [expr {$t*$dbu}]
        set groups($name) [odb::dbGroup_create $block ${name}_logic]
        $r addGroup $groups($name)
        set counts($name) 0
    }
    foreach inst [$block getInsts] {
        set n [$inst getName]
        if {[string match host/font/* $n]} {set g font
        } elseif {[string match host/* $n]} {set g mcu
        } elseif {[string match picture/* $n]} {set g animation
        } else {continue}
        $groups($g) addInst $inst
        incr counts($g)
    }
    foreach g [array names groups] {
        if {$counts($g)<100} {error "Missing $g hierarchy"}
        puts "Physical region $g contains $counts($g) standard cells."
    }
}

# Preserve the global placement while allowing the detailed legalizer to use
# a nearby free row at a block boundary for clocks and electrical repairs.
proc duet_release_regions {block} {
    foreach name {mcu font animation} {
        set group [$block findGroup ${name}_logic]
        set region [$block findRegion ${name}_region]
        if {$group ne "NULL"} {odb::dbGroup_destroy $group}
        if {$region ne "NULL"} {odb::dbRegion_destroy $region}
    }
}

proc duet_pack_rows {block scripts} {
    set input [file join $::env(STEP_DIR) region-input.tsv]
    set output [file join $::env(STEP_DIR) region-sites.tsv]
    set f [open $input w]
    foreach row [$block getRows] {
        set b [$row getBBox]
        puts $f [join [list R [$b yMin] [$b xMin] [$b xMax] [$row getSpacing] [expr {[$b yMax]-[$b yMin]}] [$row getOrient]] "\t"]
    }
    foreach name {mcu font animation} {
        set region [$block findRegion ${name}_region]
        set b [lindex [$region getBoundaries] 0]
        puts $f [join [list Z $name [$b xMin] [$b yMin] [$b xMax] [$b yMax]] "\t"]
    }
    foreach obs [$block getBlockages] {
        set b [$obs getBBox]; puts $f [join [list B [$b xMin] [$b yMin] [$b xMax] [$b yMax]] "\t"]
    }
    foreach inst [$block getInsts] {
        set b [$inst getBBox]
        if {[$inst getPlacementStatus] in {FIRM LOCKED COVER}} {
            puts $f [join [list B [$b xMin] [$b yMin] [$b xMax] [$b yMax]] "\t"]
        } else {
            set group [$inst getGroup]
            set zone shared
            if {$group ne "NULL"} {set zone [string map {_logic ""} [$group getName]]}
            puts $f [join [list C [$inst getName] $zone [$b xMin] [$b yMin] [expr {[$b xMax]-[$b xMin]}] [expr {[$b yMax]-[$b yMin]}]] "\t"]
        }
    }
    close $f
    exec python3 [file join $scripts pack_rows.py] $input $output
    duet_release_regions $block
    set f [open $output r]
    while {[gets $f line]>=0} {
        lassign [split $line "\t"] name x y orient
        set inst [$block findInst $name]
        $inst setOrient $orient
        $inst setLocation $x $y
        $inst setPlacementStatus PLACED
    }
    close $f
    check_placement
}
