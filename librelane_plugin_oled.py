from pathlib import Path

from librelane.steps import Step
from librelane.steps.openroad import RepairDesignPostGRT


@Step.factory.register()
class RepairOLEDLoads(RepairDesignPostGRT):
    id = "OLED.RepairLoads"
    name = "Balance OLED clock branches and repair slow routed nets"

    def get_script_path(self):
        return str(Path(__file__).parent / "src" / "repair_loads.tcl")

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.config = self.config.copy(PNR_CORNERS=["max_ss_125C_3v00"])
