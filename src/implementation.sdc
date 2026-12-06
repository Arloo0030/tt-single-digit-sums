# Allow headroom for the difference between routing estimates and extracted RC.
source $::env(SCRIPTS_DIR)/base.sdc
set_max_transition 1.5 [current_design]
set_max_capacitance 0.12 [current_design]
set_max_fanout 6 [current_design]
