# Allow headroom for the difference between routing estimates and extracted RC.
source $::env(SCRIPTS_DIR)/base.sdc
set_max_transition 2.0 [current_design]
set_max_capacitance 0.15 [current_design]
set_max_fanout 8 [current_design]
