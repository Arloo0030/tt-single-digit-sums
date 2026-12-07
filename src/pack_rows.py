"""Legalize region-guided global coordinates on the GF26f single-height rows."""
import sys
from pathlib import Path


def cut(gaps, left, right):
    remaining = []
    for start, end in gaps:
        if end <= left or start >= right:
            remaining.append((start, end))
        else:
            if start < left:
                remaining.append((start, left))
            if right < end:
                remaining.append((right, end))
    gaps[:] = remaining


def pack(source, destination):
    rows, zones, obstacles, cells = {}, {}, [], []
    for line in source.read_text().splitlines():
        kind, *fields = line.split("\t")
        if kind == "R":
            y, left, right, pitch, height = map(int, fields[:5])
            rows.setdefault(y, (height, pitch, left % pitch, fields[5], []))[4].append((left, right))
        elif kind == "B":
            obstacles.append(tuple(map(int, fields)))
        elif kind == "Z":
            zones[fields[0]] = tuple(map(int, fields[1:]))
        elif kind == "C":
            name, group = fields[:2]
            cells.append((name, group, *map(int, fields[2:])))
    for left, bottom, right, top in obstacles:
        for y, (height, _, _, _, gaps) in rows.items():
            if bottom < y + height and top > y:
                cut(gaps, left, right)
    sites = []
    for name, group, px, py, width, height in sorted(
            cells, key=lambda c: (c[1] == "shared", -c[4], c[3], c[2], c[0])):
        limits = zones.get(group)
        best = None
        for bounds in ([limits, None] if limits else [None]):
            for y in sorted(rows, key=lambda y: abs(py - y)):
                rh, pitch, origin, orient, gaps = rows[y]
                dy = abs(py - y)
                if best and dy > best[0]:
                    break
                if rh != height or (bounds and (y < bounds[1] or y+height > bounds[3])):
                    continue
                for left, right in gaps:
                    if bounds:
                        left, right = max(left, bounds[0]), min(right, bounds[2])
                    lo = left + (origin-left) % pitch
                    hi = right - width - (right-width-origin) % pitch
                    if hi < lo:
                        continue
                    x = max(lo, min(hi, origin + round((px-origin)/pitch)*pitch))
                    cost = dy + abs(px-x)
                    if best is None or cost < best[0]:
                        best = cost, x, y, orient
            if best:
                break
        if not best:
            raise ValueError(f"No free legal site for {name}")
        _, x, y, orient = best
        cut(rows[y][4], x, x+width)
        sites.append(f"{name}\t{x}\t{y}\t{orient}\n")
    destination.write_text("".join(sites))


if __name__ == "__main__":
    pack(Path(sys.argv[1]), Path(sys.argv[2]))
