# Build legal free intervals from cut placement rows and actual cell boundaries.
namespace eval eco_sites {variable gaps; variable geometry}
proc eco_sites::init {block} {
    variable gaps; variable geometry
    array unset gaps; array unset geometry
    set intervals [dict create]
    foreach inst [$block getInsts] {
        set b [$inst getBBox]
        dict lappend intervals [$b yMin] [list [$b xMin] [$b xMax]]
    }
    foreach row [$block getRows] {
        set b [$row getBBox]; set x [$b xMin]; set y [$b yMin]; set end [$b xMax]
        set id [$row getName]; set geometry($id) [list $x $y [$row getSpacing] [$row getOrient]]
        set gaps($id) {}
        set blocked {}
        if {[dict exists $intervals $y]} {set blocked [dict get $intervals $y]}
        foreach obs [$block getBlockages] {
            set ob [$obs getBBox]
            if {[$ob yMin]<[$b yMax] && [$ob yMax]>$y} {lappend blocked [list [$ob xMin] [$ob xMax]]}
        }
        if {[llength $blocked]} {
            foreach pair [lsort -integer -index 0 $blocked] {
                lassign $pair left right
                if {$right <= $x} {continue}
                if {$left >= $end} {break}
                if {$left > $x} {lappend gaps($id) [list $x $left]}
                set x [expr {max($x,$right)}]
            }
        }
        if {$x<$end} {lappend gaps($id) [list $x $end]}
    }
}
proc eco_sites::take {master dx dy limit} {
    variable gaps; variable geometry
    set best {}; set width [$master getWidth]; set best_distance $limit
    foreach id [lsort [array names geometry]] {
        lassign $geometry($id) origin y pitch orient
        if {abs($dy-$y)>$best_distance} {continue}
        set i -1
        foreach gap $gaps($id) {
            incr i; lassign $gap lo hi
            set lo [expr {$origin+int(ceil(double($lo-$origin)/$pitch))*$pitch}]
            set hi [expr {$origin+int(floor(double($hi-$width-$origin)/$pitch))*$pitch}]
            if {$lo>$hi} {continue}
            set x [expr {max($lo,min($hi,$origin+round(double($dx-$origin)/$pitch)*$pitch))}]
            set dist [expr {abs($dx-$x)+abs($dy-$y)}]
            if {$dist<$best_distance} {set best_distance $dist;set best [list $id $i $x $y $orient]}
        }
    }
    if {$best eq {}} {return {}}
    lassign $best id i x y orient
    lassign [lindex $gaps($id) $i] l r
    set insert {}; if {$l<$x} {lappend insert [list $l $x]}
    if {$x+$width<$r} {lappend insert [list [expr {$x+$width}] $r]}
    set gaps($id) [lreplace $gaps($id) $i $i {*}$insert]
    return [list $x $y $orient]
}
