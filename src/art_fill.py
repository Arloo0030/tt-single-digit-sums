"""Place GF180 dummy active under the Metal4 artwork reservation."""
try:
    import klayout.db as db
except ImportError:
    import pya as db


def fill(source, destination):
    import sys
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from duet_art import art_region
    layout = db.Layout()
    layout.read(str(source))
    metal = layout.layer(46, 0)
    top = layout.top_cell()
    box = db.Box(*(round(v/layout.dbu) for v in (298, 18, 328, 52)))
    if not (db.Region(top.begin_shapes_rec_touching(metal, box)) & db.Region(box)).is_empty():
        raise ValueError("Metal4 already occupies the art window")
    top.shapes(metal).insert(art_region(db, layout.dbu))
    shapes = layout.top_cell().shapes(layout.layer(22, 4))  # GF180 COMP_Dummy
    for row, y in enumerate((24, 32, 40)):
        for x in (304, 312):
            x += (row % 2) * 1.6
            shapes.insert(db.Box(*(round(v/layout.dbu) for v in (x, y, x+5, y+5))))
    layout.write(str(destination))


if __name__ == "__main__":
    fill(input_gds, output_gds)  # Variables passed via KLayout -rd.
