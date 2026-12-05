# Exports the picked items of the Ultimate low-poly pack into the world's own vertex format.
#   blender -b --python export_pack.py -- <pack dir with Zone_ (N).blend> <out dir>
# Writes <out>/pack.bin (same record layout as the bake's meshes.bin: name, flags, n, positions,
# normals, RGBA colors, uv) and <out>/pack.json (footprints for the world generator).
# Colors: the pack paints with a palette texture (UV lookup) times an optional color attribute;
# both are baked into vertex colors so the items use the island's flat-shaded world shader.
# The emission palette marks windows/lamps: those corners get uv.y = 1 (glow at night).
# Wind sway (uv.x) grows with height on foliage. Positions are Godot space: x, z(up), -y,
# origin at the bottom center of the item; the item's front faces +Z.
import bpy, bmesh, sys, os, json, struct, math, importlib.util
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
pack_dir, out_dir = args[0], args[1]
only = set(args[2].split(",")) if len(args) > 2 else None
spec = importlib.util.spec_from_file_location("picks", os.path.join(os.path.dirname(__file__), "pack_picks.py"))
picks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(picks)
os.makedirs(out_dir, exist_ok=True)


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin_to_srgb(c):
    c = max(0.0, min(1.0, c))
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


class Img:
    def __init__(self, im):
        self.w, self.h = im.size
        self.px = list(im.pixels)  # unconverted (sRGB values for byte images)

    def at(self, u, v):
        x = min(self.w - 1, max(0, int((u % 1.0) * self.w)))
        y = min(self.h - 1, max(0, int((v % 1.0) * self.h)))
        i = (y * self.w + x) * 4
        return self.px[i:i + 4]


def material_info(m):
    """(albedo image name, emission image name, uses color attribute)"""
    alb = emi = None
    attr = False
    if m is None or not m.use_nodes:
        return alb, emi, attr
    nt = m.node_tree
    bsdf = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    def src(sock):
        if not sock.is_linked:
            return None
        return sock.links[0].from_node
    if bsdf:
        n = src(bsdf.inputs["Base Color"])
        if n is not None and n.type == 'MIX':
            for s in n.inputs:
                if s.is_linked:
                    fn = s.links[0].from_node
                    if fn.type == 'TEX_IMAGE':
                        alb = fn.image.name
                    if fn.type == 'ATTRIBUTE':
                        attr = True
        elif n is not None and n.type == 'TEX_IMAGE':
            alb = n.image.name
        e = src(bsdf.inputs["Emission Color"])
        if e is not None and e.type == 'TEX_IMAGE' and bsdf.inputs["Emission Strength"].default_value > 0:
            emi = e.image.name
    return alb, emi, attr


WINDOW_CELLS = {tuple(int(x) for x in c.split(",")) for c in os.environ.get("WINDOW_CELLS", "7,0;0,5").split(";") if c}
records = []
catalog = {}
by_zone = {}
for pid, (zone, item, kind) in picks.PICKS.items():
    if only and pid not in only:
        continue
    by_zone.setdefault(zone, []).append((pid, item, kind))

for zone, items in sorted(by_zone.items()):
    path = os.path.join(pack_dir, picks.ZONE_FILE.format(zone))
    bpy.ops.wm.open_mainfile(filepath=path, load_ui=False, use_scripts=False)
    images = {im.name: Img(im) for im in bpy.data.images if im.size[0] > 0}
    dg = bpy.context.evaluated_depsgraph_get()
    for pid, item, kind in items:
        obj = next((o for o in bpy.data.objects if o.type == 'MESH' and o.name.endswith("_Item_" + item)), None)
        if obj is None:
            print("MISSING", pid, zone, item)
            continue
        ev = obj.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        mw = obj.matrix_world
        wv = [mw @ v.co for v in me.vertices]
        mn = Vector((min(p.x for p in wv), min(p.y for p in wv), min(p.z for p in wv)))
        mx = Vector((max(p.x for p in wv), max(p.y for p in wv), max(p.z for p in wv)))
        base = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z + getattr(picks, "SINK", {}).get(pid, 0.0)))
        height = max(mx.z - mn.z, 0.01)
        uvl = me.uv_layers.active.data if me.uv_layers.active else None
        ca = me.color_attributes.get("Color") or (me.color_attributes[0] if len(me.color_attributes) else None)
        minfo = [material_info(s.material) for s in obj.material_slots] or [(None, None, False)]
        nrm_m = mw.to_3x3().inverted().transposed()
        P, N, C, U = [], [], [], []
        glow_tris = 0
        for tri in me.loop_triangles:
            alb, emi, use_attr = minfo[min(tri.material_index, len(minfo) - 1)]
            n = (nrm_m @ tri.normal).normalized()
            gl = 0.0
            tv = [wv[me.loops[li].vertex_index] for li in tri.loops]
            longest = max((tv[0] - tv[1]).length, (tv[1] - tv[2]).length, (tv[2] - tv[0]).length)
            # a window is a small panel in a wall (the dark-gray palette cell is also used for trims,
            # cornices and awnings, which must not light up at night)
            pane = abs(n.z) < 0.35 and longest < 3.2
            cols = []
            for li in tri.loops:
                vi = me.loops[li].vertex_index
                uv = uvl[li].uv if uvl else (0.5, 0.5)
                rgb = [0.8, 0.8, 0.8]
                if alb in images:
                    t = images[alb].at(uv[0], uv[1])
                    rgb = [srgb_to_lin(t[0]), srgb_to_lin(t[1]), srgb_to_lin(t[2])]
                if use_attr and ca is not None:
                    d = ca.data[li if ca.domain == 'CORNER' else vi].color
                    rgb = [rgb[0] * d[0], rgb[1] * d[1], rgb[2] * d[2]]
                tint = getattr(picks, "TINT", {}).get(pid)
                if tint:
                    rgb = [rgb[0] * tint[0], rgb[1] * tint[1], rgb[2] * tint[2]]
                # (rocks share a palette cell with the emission map, and parked vehicles keep their
                # lights off: neither glows)
                if emi in images and kind != "rock" and (kind != "vehicle" or pid == "locomotive") and pid != "sleeping_bag":
                    e = images[emi].at(uv[0], uv[1])
                    if e[0] + e[1] + e[2] > 0.15:
                        gl = 1.6   # neon and lamps: always lit
                if gl == 0.0 and kind == "building" and (int(uv[0] * 8), int(uv[1] * 8)) in WINDOW_CELLS:
                    grayish = abs(rgb[0] - rgb[2]) < 0.02 and abs(rgb[0] - rgb[1]) < 0.02
                    if pane or not grayish:
                        gl = 0.75      # window glass: warm light at night
                cols.append([lin_to_srgb(c) for c in rgb])
            if gl > 0:
                glow_tris += 1
            # Godot's front faces wind clockwise, Blender's counter-clockwise: reverse each triangle
            for k, li in reversed(list(enumerate(tri.loops))):
                p = wv[me.loops[li].vertex_index] - base
                P += [p.x, p.z, -p.y]
                N += [n.x, n.z, -n.y]
                C += cols[k] + [1.0]
                h = max(0.0, p.z) / height
                sway = 0.0
                if kind == "tree":
                    sway = max(0.0, h - 0.35) * 0.9
                elif kind in ("bush", "grass"):
                    sway = h * (0.5 if kind == "bush" else 0.8)
                U += [sway, gl]
        # trunk: footprint of everything in the bottom 0.8 m
        low = [p for p in wv if p.z < mn.z + 0.8]
        trunk = 0.0
        if low:
            trunk = max(max(abs(p.x - base.x) for p in low), max(abs(p.y - base.y) for p in low))
        size = mx - mn
        catalog[pid] = {
            "kind": kind, "zone": zone, "item": item,
            # Godot axes: x, y up, z
            "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)],
            "trunk": round(trunk, 3), "tris": len(me.loop_triangles), "glow_tris": glow_tris,
        }
        records.append((pid, P, N, C, U))
        ev.to_mesh_clear()
        print("item", pid, catalog[pid])

with open(os.path.join(out_dir, "pack.bin"), "wb") as f:
    f.write(struct.pack("<I", 0x4B434150))
    for pid, P, N, C, U in records:
        nm = pid.encode()
        n = len(P) // 3
        f.write(struct.pack("<I", len(nm)) + nm + struct.pack("<II", 0, n))
        f.write(struct.pack("<%df" % len(P), *P))
        f.write(struct.pack("<%df" % len(N), *N))
        f.write(struct.pack("<%df" % len(C), *C))
        f.write(struct.pack("<%df" % len(U), *U))
existing = {}
cpath = os.path.join(out_dir, "pack.json")
json.dump(catalog, open(cpath, "w"), indent=1, sort_keys=True)
print("wrote", len(records), "items")
