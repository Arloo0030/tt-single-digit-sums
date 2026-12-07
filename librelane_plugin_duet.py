"""Allow clock and timing buffers to be placed inside the controller cluster."""
from pathlib import Path
import re
from librelane.common import Path as FlowPath
from librelane.state import DesignFormat
from librelane.steps import Step
from librelane.steps.openroad import CTS, OpenROADStep, RepairDesignPostGPL, RepairDesignPostGRT


@Step.factory.register()
class PreplaceDrivers(OpenROADStep):
    id = "Duet.PreplaceDrivers"
    name = "Apply measured driver strengths before cell placement"

    def get_script_path(self):
        return str(Path(__file__).resolve().parent / "src" / "preplace_drivers.tcl")


@Step.factory.register()
class ReleasePlacementFence(OpenROADStep):
    id = "Duet.ReleasePlacementFence"
    name = "Release controller fence after global placement"

    def get_script_path(self):
        return str(Path(__file__).resolve().parent / "src" / "release_fence.tcl")


@Step.factory.register()
class RepairPlaced(RepairDesignPostGPL):
    id = "Duet.RepairPlaced"
    name = "Repair placed drivers and cluster loads"

    def get_script_path(self):
        return str(Path(__file__).resolve().parent / "src" / "repair_placed.tcl")


@Step.factory.register()
class PlaceClockTree(CTS):
    id = "Duet.PlaceClockTree"
    name = "Redistribute cells after clock-tree insertion"

    def get_script_path(self):
        return str(Path(__file__).resolve().parent / "src" / "cts_place.tcl")


@Step.factory.register()
class RepairRouted(RepairDesignPostGRT):
    def run(self, state_in, **kwargs):
        return OpenROADStep.run(self, state_in, corners=["max_ss_125C_3v00"], **kwargs)

    id = "Duet.RepairRouted"
    name = "Repair routed drivers and clock branches"

    def get_script_path(self):
        return str(Path(__file__).resolve().parent / "src" / "repair_routed.tcl")


@Step.factory.register()
class FillArtWindow(Step):
    id = "Duet.FillArtWindow"
    name = "Add GF180 dummy active below the art window"
    inputs = [DesignFormat.GDS]
    outputs = [DesignFormat.GDS, DesignFormat.MAG_GDS, DesignFormat.KLAYOUT_GDS]

    def run(self, state_in, **kwargs):
        script = str(Path(__file__).resolve().parent / "src" / "art_fill.py")
        updates = {}
        for fmt in self.outputs:
            source = state_in[fmt]
            if source is None:
                continue
            destination = Path(self.step_dir) / (self.config["DESIGN_NAME"] + "." + fmt.extension)
            self.run_subprocess(["klayout", "-b", "-r", script, "-rd", f"input_gds={source}",
                                 "-rd", f"output_gds={destination}"])
            updates[fmt] = FlowPath(str(destination))
        return updates, {}


@Step.factory.register()
class ProtectArtLEF(Step):
    id = "Duet.ProtectArtLEF"
    name = "Reserve the artwork in the macro abstract"
    inputs = [DesignFormat.LEF]
    outputs = [DesignFormat.LEF]

    def run(self, state_in, **kwargs):
        source = Path(state_in[DesignFormat.LEF])
        text, count = re.subn(r"(?m)^  OBS[ \t]*$", "  OBS\n      LAYER Metal4 ;\n        RECT 297 3 329 39 ;", source.read_text())
        if count != 1:
            raise ValueError("Expected one macro obstruction section")
        dest = Path(self.step_dir) / source.name
        dest.write_text(text)
        return {DesignFormat.LEF: FlowPath(str(dest))}, {}
