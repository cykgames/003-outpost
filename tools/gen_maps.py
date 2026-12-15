"""Generate W5 biome maps (map_dunes.tscn / map_grove.tscn) for 003-outpost.

Deterministic layouts: different tile fill pattern, path topology, water,
decor set, slot placement, spawn pattern and enemy mix per map. Run:
    python tools/gen_maps.py
"""
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "scenes", "maps")

PATH_CENTER = (4, 2)   # atlas coords of the walkable path-center tile
FILL_A = (1, 1)
FILL_B = (5, 3)
SLOT = (0, 0)          # scene-tile atlas coords (source 1, alt 1)

WATER = {
    "tl": (0, 5), "t": (1, 5), "tr": (2, 5),
    "ml": (0, 6), "c": (3, 7), "mr": (4, 6),
    "bl": (0, 7), "b": (1, 7), "br": (2, 7),
}

# Dunes decor: gray rock / brown scorch / mossy ruin only. The 11 green-bush
# atlas coords (5,0)(6,0)(5,1)(6,1)(5,2)(6,3)(5,5)(6,5)(5,6)(6,6)(5,7) were
# replaced — a desert map must not be dominated by green foliage (W5 FIX3).
# Green rule (tilesheet avg rgb): g > r+0.02 AND (g-b) > 0.18; every coord
# below classifies non-green.
DUNES_DECOR = [(5, 4), (6, 4), (1, 3), (2, 3), (3, 3), (2, 4),
               (0, 3), (4, 3), (0, 4), (4, 4), (3, 4)]
GROVE_DECOR = [(0, 3), (0, 4), (2, 3), (3, 3), (3, 4), (4, 4), (2, 4), (1, 3), (6, 3)]


def seg_cells(a, b):
    cells = []
    x0, y0 = a
    x1, y1 = b
    if x0 == x1:
        for y in range(min(y0, y1), max(y0, y1) + 1):
            cells.append((x0, y))
    else:
        for x in range(min(x0, x1), max(x0, x1) + 1):
            cells.append((x, y0))
    return cells


def build(name, w, h, path_segs, spawns, slots, decor_set, decor_period,
          water_rect, enemy_mix, enemy_count, objective_cell, cam_pos,
          air_poly, tint, fill_pocket_mod):
    path = set()
    for a, b in path_segs:
        path.update(seg_cells(a, b))
    water = set()
    if water_rect:
        x0, y0, x1, y1 = water_rect
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                water.add((x, y))
    slot_set = set(slots)

    layer0 = []
    layer1 = []
    for y in range(h):
        for x in range(w):
            if (x, y) in path:
                layer0.append((x, y, 0, PATH_CENTER, 0))
            elif (x, y) in water:
                layer0.append((x, y, 0, water_at(water_rect, x, y), 0))
            elif (x * 7 + y * 13) % fill_pocket_mod == 0:
                layer0.append((x, y, 0, FILL_B, 0))
            else:
                layer0.append((x, y, 0, FILL_A, 0))
    for y in range(h):
        for x in range(w):
            if (x, y) in path or (x, y) in water or (x, y) in slot_set:
                continue
            if (x * 31 + y * 17) % decor_period == 0:
                idx = (x * 5 + y * 3) % len(decor_set)
                layer1.append((x, y, 0, decor_set[idx], 0))
    for (x, y) in slots:
        layer1.append((x, y, 1, SLOT, 1))

    def pack(cells):
        vals = []
        for (x, y, src, (ax, ay), alt) in cells:
            vals.append("%d, %d, %d" % (x | (y << 16), src | (ax << 16),
                                        ay | (alt << 16)))
        return "PackedInt32Array(%s)" % ", ".join(vals)

    ox, oy = objective_cell
    obj_pos = (ox * 128 + 64, oy * 128 + 64)
    lines = []
    lines.append('[gd_scene load_steps=2 format=3]')
    lines.append('')
    lines.append('[ext_resource type="PackedScene" uid="uid://covoab3tdrgeg" '
                 'path="res://scenes/maps/map.tscn" id="1_kisry"]')
    lines.append('')
    lines.append('[sub_resource type="NavigationPolygon" id="NavigationPolygon_air"]')
    lines.append('resource_local_to_scene = true')
    ax0, ay0, ax1, ay1 = air_poly
    lines.append('vertices = PackedVector2Array(%d, %d, %d, %d, %d, %d, %d, %d)'
                 % (ax0, ay0, ax1, ay0, ax1, ay1, ax0, ay1))
    lines.append('polygons = Array[PackedInt32Array]([PackedInt32Array(0, 1, 2, 3)])')
    lines.append('outlines = Array[PackedVector2Array]([PackedVector2Array(%d, %d, %d, %d, %d, %d, %d, %d)])'
                 % (ax0, ay0, ax1, ay0, ax1, ay1, ax0, ay1))
    lines.append('')
    lines.append('[node name="%s" instance=ExtResource("1_kisry")]' % name)
    lines.append('')
    lines.append('[node name="TileMap" parent="." index="0"]')
    lines.append('layer_0/tile_data = %s' % pack(layer0))
    lines.append('layer_1/tile_data = %s' % pack(layer1))
    lines.append('')
    lines.append('[node name="AircraftNavRegion" parent="." index="1"]')
    lines.append('navigation_polygon = SubResource("NavigationPolygon_air")')
    lines.append('')
    lines.append('[node name="Camera2D" parent="." index="2"]')
    lines.append('position = Vector2(%d, %d)' % cam_pos)
    lines.append('zoom = Vector2(0.25, 0.25)')
    lines.append('')
    lines.append('[node name="Objective" parent="." index="3"]')
    lines.append('position = Vector2(%d, %d)' % obj_pos)
    lines.append('')
    lines.append('[node name="Spawner" parent="." index="4"]')
    lines.append('spawn_rate = 3.0')
    lines.append('enemy_count = %d' % enemy_count)
    mix = ", ".join('"%s": %d' % (k, v) for k, v in enemy_mix.items())
    lines.append('enemies = { %s }' % mix)
    for i, (sx, sy, stype) in enumerate(spawns, start=1):
        lines.append('')
        lines.append('[node name="SpawnLocation%d" parent="Spawner/SpawnsContainer" index="%d"]'
                     % (i, i - 1))
        lines.append('position = Vector2(%d, %d)' % (sx * 128 + 64, sy * 128 + 64))
        if stype == 1:
            lines.append('spawn_type = 1')
    lines.append('')
    lines.append('[node name="CanvasModulate" parent="."]')
    lines.append('color = Color(%s, 1)' % ", ".join("%.3f" % c for c in tint))
    lines.append('')
    lines.append('[editable path="Spawner"]')
    path_out = os.path.join(OUT, "map_%s.tscn" % name.lower())
    with open(path_out, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %s (layer0=%d layer1=%d)" % (path_out, len(layer0), len(layer1)))


def water_at(rect, x, y):
    x0, y0, x1, y1 = rect
    top = (y == y0)
    bottom = (y == y1)
    left = (x == x0)
    right = (x == x1)
    if top and left:
        return WATER["tl"]
    if top and right:
        return WATER["tr"]
    if bottom and left:
        return WATER["bl"]
    if bottom and right:
        return WATER["br"]
    if top:
        return WATER["t"]
    if bottom:
        return WATER["b"]
    if left:
        return WATER["ml"]
    if right:
        return WATER["mr"]
    return WATER["c"]


if __name__ == "__main__":
    build(
        name="Dunes", w=44, h=28,
        path_segs=[((2, 6), (14, 6)), ((14, 6), (14, 14)), ((14, 14), (30, 14)),
                   ((30, 14), (30, 22)), ((30, 22), (40, 22)),
                   ((2, 20), (14, 20)), ((14, 20), (14, 14))],
        spawns=[(2, 6, 0), (2, 20, 0), (22, 2, 1)],
        slots=[(6, 8), (10, 8), (16, 10), (16, 16), (22, 12), (26, 16),
               (32, 16), (32, 24), (36, 20), (20, 20), (8, 16), (12, 4)],
        decor_set=DUNES_DECOR, decor_period=19, water_rect=None,
        enemy_mix={"infantry_t1": 32, "infantry_t2": 30, "tank": 30,
                   "helicopter": 8},
        enemy_count=24, objective_cell=(40, 22), cam_pos=(2816, 1792),
        air_poly=(128, -512, 5760, 4096), tint=(1.0, 0.93, 0.82),
        fill_pocket_mod=9,
    )
    build(
        name="Grove", w=47, h=32,
        path_segs=[((4, 4), (4, 16)), ((4, 16), (16, 16)), ((16, 16), (16, 26)),
                   ((16, 26), (30, 26)), ((30, 26), (30, 10)), ((30, 10), (42, 10)),
                   ((44, 28), (30, 28)), ((30, 28), (30, 26))],
        spawns=[(4, 4, 0), (44, 28, 0), (24, 2, 1)],
        slots=[(6, 8), (6, 14), (10, 18), (18, 18), (18, 24), (24, 24),
               (28, 22), (28, 16), (28, 8), (34, 12), (38, 12), (20, 8)],
        decor_set=GROVE_DECOR, decor_period=11, water_rect=(8, 20, 12, 24),
        enemy_mix={"infantry_t1": 35, "infantry_t2": 30, "tank": 10,
                   "helicopter": 6},
        enemy_count=22, objective_cell=(42, 10), cam_pos=(3008, 2048),
        air_poly=(256, -512, 6272, 4608), tint=(0.92, 1.0, 0.94),
        fill_pocket_mod=7,
    )