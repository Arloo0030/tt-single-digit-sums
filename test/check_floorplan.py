"""Audit a routed GF26d DEF and GDS. Requires the klayout Python package."""
import argparse
import json
import re
from pathlib import Path

import klayout.db as db
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from duet_art import art_region

ART = (298, 18, 328, 52)
FENCE = (4, 4, 140, 156)

def inside(bounds, window):
    return all((bounds[0] >= window[0], bounds[1] >= window[1],
                bounds[2] <= window[2], bounds[3] <= window[3]))

def overlaps(a, b):
    return min(a[2], b[2]) > max(a[0], b[0]) and min(a[3], b[3]) > max(a[1], b[1])

def run(def_file, gds_file, group_def=None, cell_lef=None):
    layout = db.Layout()
    layout.read(str(gds_file))
    top = layout.top_cell()
    rectangle = db.Box(*(round(v/layout.dbu) for v in ART))
    # GF180MCU Metal4 drawing. Recursive lookup includes the top-level PDN.
    metal = layout.find_layer(46, 0)
    if metal is None:
        raise ValueError("No Metal4 in routed GDS")
    clipped = db.Region(top.begin_shapes_rec_touching(metal, rectangle)) & db.Region(rectangle)
    text = def_file.read_text()
    dbu = int(re.search(r'UNITS DISTANCE MICRONS (\d+)', text)[1])
    section = text[text.index('\nCOMPONENTS '):text.index('END COMPONENTS')]
    placements = re.findall(r'- (\S+) (\S+).*?\+ (?:PLACED|FIXED) \( (\d+) (\d+) \) (\w+)',section)
    if not placements:
        raise ValueError("Empty DEF component list")
    comp = {}
    lef_sizes = {}
    if cell_lef:
        lef_sizes = {m:(float(w),float(h)) for m,w,h in re.findall(
            r'MACRO (\S+).*?\bSIZE ([\d.]+) BY ([\d.]+)',cell_lef.read_text(),re.S)}
    crossing = []
    for name, master, x, y, orient in placements:
        cell = layout.cell(master)
        if cell is None:
            raise ValueError('GDS is missing DEF master '+master)
        # On this GF row architecture N/S/FN/FS do not swap width and height.
        if orient not in ('N','S','FN','FS'):
            raise ValueError('Unsupported rotation '+orient)
        box=cell.bbox()
        llx,lly=int(x)/dbu,int(y)/dbu
        width,height = lef_sizes[master] if cell_lef else (box.width()*layout.dbu,box.height()*layout.dbu)
        bounds=(llx,lly,llx+width,lly+height)
        comp[name]=bounds
        if overlaps(bounds, ART):crossing.append(name)
    groups = re.search(r'\nGROUPS \d+ ;(.*?)END GROUPS',group_def.read_text() if group_def else text,re.S)
    names = re.search(r'- control_logic\s+(.*?)\s*\+ REGION',groups[1],re.S) if groups else None
    members = names[1].split() if names else []
    outside = [n for n in members if n not in comp or not inside(comp[n], FENCE)]
    picture = [n for n in comp if n.startswith('picture')]
    mismatch = clipped ^ art_region(db, layout.dbu)
    return dict(top=top.name, art_rectangle_um=ART, metal4_area_in_window_um2=clipped.area()*layout.dbu**2,
                art_xor_um2=mismatch.area()*layout.dbu**2,
                overlapping_instances=crossing, control_members=len(members), control_outside=outside,
                picture_instances=len(picture), picture_overlapping_controller=sum(overlaps(comp[n],FENCE) for n in picture))

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('routed_def',type=Path)
    p.add_argument('gds',type=Path)
    p.add_argument('--group-def',type=Path)
    p.add_argument('--cell-lef',type=Path,required=True)
    a=p.parse_args()
    result=run(a.routed_def,a.gds,a.group_def,a.cell_lef)
    print(json.dumps(result,indent=2))
    if not re.search(r'DIEAREA\s+\( 0 0 \) \( 693280 650720 \)',a.routed_def.read_text()):
        raise ValueError("Expected GF26f digital 1x2 dimensions")
    if result['art_xor_um2'] or result['overlapping_instances'] or not result['picture_instances']:
        raise SystemExit(1)
