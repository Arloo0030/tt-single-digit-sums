# Extract the maximum-RC interconnect of the current, detailed-routed DEF.
source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
set pdk [file join $::env(PDK_ROOT) $::env(PDK)]
set lib gf180mcu_fd_sc_mcu7t5v0
set ::env(RCX_LEF) [file join $pdk libs.ref $lib techlef ${lib}__max.tlef]
read_lefs RCX_LEF
read_def $::env(OLED_MEASURE_DEF)
define_process_corner -ext_model_index 0 CURRENT_CORNER
extract_parasitics -ext_model_file [file join $pdk libs.tech openlane rules.openrcx.gf180mcuD.max] -lef_res
write_spef $::env(OLED_MEASURE_SPEF)
