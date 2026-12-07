"""GF180 Metal4 artwork in macro coordinates, viewed from above."""
from pathlib import Path


def art_region(db, dbu):
    rows = Path(__file__).with_name("duet_art.mask").read_text().splitlines()
    region = db.Region()
    for row, pixels in enumerate(rows):
        for col, pixel in enumerate(pixels):
            if pixel == "#":
                x = 300.0 + col * 0.90
                y = 24.0 + (len(rows) - 1 - row) * 0.90
                region.insert(db.Box(*(round(v / dbu) for v in (x, y, x+0.90, y+0.90))))
    return region.merged()
