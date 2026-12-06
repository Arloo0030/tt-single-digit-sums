from pathlib import Path

from librelane.steps import Step
from librelane.steps.openroad import OpenROADStep, RepairDesignPostGRT


@Step.factory.register()
class RepairOLEDLoads(RepairDesignPostGRT):
    id = "OLED.RepairLoads"
    name = "Balance OLED clock branches and repair slow routed nets"

    def get_script_path(self):
        return str(Path(__file__).parent / "src" / "repair_loads.tcl")

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.config = self.config.copy(PNR_CORNERS=["max_ss_125C_3v00"])


@Step.factory.register()
class RepairExtractedLoads(RepairDesignPostGRT):
    id = "OLED.RepairExtractedLoads"
    name = "Check detailed-wire loads and place local repeaters"

    def get_script_path(self):
        return str(Path(__file__).parent / "src" / "repair_extracted.tcl")

    def run(self, state_in, **kwargs):
        return OpenROADStep.run(self, state_in, corners=["max_ss_125C_3v00"], **kwargs)
