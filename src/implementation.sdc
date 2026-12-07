# Implementation guard bands only. Signoff uses the original LibreLane SDC.
source $::env(SCRIPTS_DIR)/base.sdc
set_max_transition 2.8 [current_design]
set_max_capacitance 0.18 [current_design]
set_max_fanout 8 [current_design]
