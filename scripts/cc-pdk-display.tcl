if {[info exists ::env(CC_START_PALETTE)] && $::env(CC_START_PALETTE) ne ""} {
    set ccStartPalette $::env(CC_START_PALETTE)
    if {[file extension $ccStartPalette] eq ".tcl"} {
        source $ccStartPalette
    } else {
        dr::loadDisplayResources -filePath $ccStartPalette -format drf
    }
    puts "CC_DISPLAY_PALETTE $ccStartPalette"
    unset ccStartPalette
} elseif {![info exists ::env(CC_START_TECH)] || $::env(CC_START_TECH) eq "all"} {
    source /home/eda/display/gt2n/gt2_layer_colors.tcl
}
