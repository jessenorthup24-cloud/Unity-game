# Splits the big rigs of the Lowpoly Vehicle Mega Pack (Trucks & Buses.blend) into a tractor cab
# and a trailer, each exported like export_vehicles.py does: a "Body" mesh with its origin on the
# ground under its middle, facing Blender +Y (= Godot -Z), and "Wheel_<n>" (+ "WheelFix_<n>")
# children on the axle centres. Body parts are split by loose part: a part whose middle is behind
# the cut line goes with the trailer. The cut is chosen per truck (just behind the cab's rear
# wheels, in the pack's own coordinates after turning the truck to face +Y) because the trailers'
# landing legs and the cabs' mud flaps sit close together. A trailer's fridge unit (a small box up
# behind the cab) goes with the trailer too.
# Prints the kingpin (fifth wheel) position in both frames for VehicleCatalog / Trailers.
# Usage: python export_rigs.py -- <pack dir> <out dir> <object>:<cab id>:<trailer id>:<cut y> ...
import bpy, bmesh, sys, os, math, mathutils

args = sys.argv[sys.argv.index("--") + 1:]
pack, out = args[0], args[1]
os.makedirs(out, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(pack, "Trucks & Buses.blend"), load_ui=False, use_scripts=False)
RZ = mathutils.Matrix.Rotation(math.radians(90), 4, 'Z')


def mesh_bbox(me):
    xs = [v.co for v in me.vertices]
    mn = mathutils.Vector((min(p.x for p in xs), min(p.y for p in xs), min(p.z for p in xs)))
    mx = mathutils.Vector((max(p.x for p in xs), max(p.y for p in xs), max(p.z for p in xs)))
    return mn, mx


def split_wheel(me):
    """Splits a wheel mesh into the spinning tire/rim and static extras (fenders, swingarms,
    exhaust pieces) by loose parts. Returns (spin_mesh, fix_mesh or None, axle_center, radius)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    # connectivity: faces join their corners, and corners at the same spot are the same point
    # (these meshes are flat-shaded with every triangle's vertices split)
    n = len(bm.verts)
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb
    spot = {}
    for v in bm.verts:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        if k in spot:
            union(v.index, spot[k])
        else:
            spot[k] = v.index
    for f in bm.faces:
        vs = [v.index for v in f.verts]
        for a in vs[1:]:
            union(vs[0], a)
    groups = {}
    for v in bm.verts:
        groups.setdefault(find(v.index), []).append(v)
    parts = []
    for comp in groups.values():
        ys = [x.co.y for x in comp]
        zs = [x.co.z for x in comp]
        xs = [x.co.x for x in comp]
        parts.append({"verts": comp, "y": ((min(ys) + max(ys)) / 2, max(ys) - min(ys)),
                      "z": ((min(zs) + max(zs)) / 2, max(zs) - min(zs)), "x": (min(xs), max(xs))})
    # the tire: the part with the biggest vertical extent that is about as long as it is tall
    round_parts = [p for p in parts if p["z"][1] > 0.0 and abs(p["y"][1] - p["z"][1]) < 0.12 * p["z"][1]]
    tire = max(round_parts or parts, key=lambda p: p["z"][1])
    c = mathutils.Vector((0.0, tire["y"][0], tire["z"][0]))
    r = tire["z"][1] / 2
    xs = [x.co.x for p in parts for x in p["verts"]]
    spin_ids = set()
    for p in parts:
        cy, ey = p["y"]
        cz, ez = p["z"]
        centered = abs(cy - c.y) < 0.06 * r + 0.01 and abs(cz - c.z) < 0.06 * r + 0.01 and abs(ey - ez) < 0.25 * max(ez, 0.01)
        if centered:
            for x in p["verts"]:
                spin_ids.add(x.index)
    sx = [bm.verts[i].co.x for i in spin_ids]
    c.x = (min(sx) + max(sx)) / 2
    bm.free()
    spin = me.copy()
    fix = me.copy()
    _keep(spin, spin_ids, True)
    _keep(fix, spin_ids, False)
    if len(fix.vertices) == 0:
        bpy.data.meshes.remove(fix)
        fix = None
    return spin, fix, c, r


def _keep(me, ids, inside):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    kill = [v for v in bm.verts if (v.index in ids) != inside]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    bm.to_mesh(me)
    bm.free()




def parts_of(me):
    """Loose parts of a flat-shaded mesh: lists of vertex indices."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    parent = list(range(len(bm.verts)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    spot = {}
    for v in bm.verts:
        k = (round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))
        if k in spot:
            parent[find(v.index)] = find(spot[k])
        else:
            spot[k] = v.index
    for f in bm.faces:
        vs = [v.index for v in f.verts]
        for a in vs[1:]:
            parent[find(a)] = find(vs[0])
    groups = {}
    for v in bm.verts:
        groups.setdefault(find(v.index), []).append(v.index)
    bm.free()
    return list(groups.values())


def export(sc, path):
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_active_scene=True,
                                  export_apply=False, export_yup=True, export_texcoords=True,
                                  export_normals=True, export_materials='EXPORT',
                                  export_image_format='AUTO', export_extras=False,
                                  export_cameras=False, export_lights=False, export_animations=False)


def build(vid, body_me, wheels, center):
    """One export: body mesh (already turned) moved so `center` is the origin, plus wheels."""
    T = mathutils.Matrix.Translation(-center)
    sc = bpy.data.scenes.new("Export_" + vid)
    body_me.transform(T)
    body = bpy.data.objects.new("Body", body_me)
    sc.collection.objects.link(body)
    info = []
    for i, w in enumerate(wheels):
        me = w.data.copy()
        me.transform(T @ RZ @ w.matrix_world)
        spin_me, fix_me, c, r = split_wheel(me)
        spin_me.transform(mathutils.Matrix.Translation(-c))
        wo = bpy.data.objects.new("Wheel_%d" % i, spin_me)
        wo.location = c
        wo.parent = body
        sc.collection.objects.link(wo)
        if fix_me is not None:
            fix_me.transform(mathutils.Matrix.Translation(-c))
            fo = bpy.data.objects.new("WheelFix_%d" % i, fix_me)
            fo.location = c
            fo.parent = body
            sc.collection.objects.link(fo)
        info.append((round(c.y, 2), round(r, 3)))
        bpy.data.meshes.remove(me)
    path = os.path.join(out, vid + ".glb")
    export(sc, path)
    a, b = mesh_bbox(body.data)
    print("EXPORTED", vid, "size", tuple(round(v, 2) for v in (b - a)), os.path.getsize(path) // 1024, "KB", "wheels", info)
    for o in list(sc.collection.objects):
        me = o.data
        bpy.data.objects.remove(o)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    bpy.data.scenes.remove(sc)


for job in args[2:]:
    obj_name, cab_id, trl_id, cut = job.split(":")
    cut = float(cut)
    root = bpy.data.objects[obj_name]
    me = root.data.copy()
    me.transform(RZ @ root.matrix_world)
    cab_v, trl_v = set(), set()
    for part in parts_of(me):
        ys = [me.vertices[i].co.y for i in part]
        zs = [me.vertices[i].co.z for i in part]
        mid = (min(ys) + max(ys)) / 2
        # the fridge unit on a trailer's front face sits up behind the cab: a plain box (few
        # vertices) high up, just ahead of the cut. It belongs to the trailer.
        reefer = len(part) <= 60 and min(zs) > 1.9 and mid < cut + 3.5
        (trl_v if mid < cut or reefer else cab_v).update(part)

    def keep(src, ids):
        m = src.copy()
        _keep(m, ids, True)
        return m
    cab_me = keep(me, cab_v)
    trl_me = keep(me, trl_v)
    wheels = [c for c in root.children if c.type == 'MESH' and "Wheel" in c.name]
    def wy(w):
        pts = [RZ @ w.matrix_world @ v.co for v in w.data.vertices]
        return (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    cab_w = [w for w in wheels if wy(w) > cut]
    trl_w = [w for w in wheels if wy(w) <= cut]
    # kingpin: over the middle of the cab's driven (rear) axles, at the trailer's front underside
    axles = sorted(set(round(wy(w), 2) for w in cab_w), reverse=True)
    rear = axles[1:] if len(axles) > 1 else axles
    ky = sum(rear) / len(rear)
    near = [v.co.z for v in trl_me.vertices if abs(v.co.y - ky) < 0.6 and 0.5 < v.co.z < 1.6]
    kz = min(near) if near else 1.1
    def ctr(m):
        a, b = mesh_bbox(m)
        return mathutils.Vector(((a.x + b.x) / 2, (a.y + b.y) / 2, 0.0))
    cc, tc = ctr(cab_me), ctr(trl_me)
    cc.z = min(v.co.z for v in cab_me.vertices)
    tc.z = cc.z
    # Godot: x = x, y = z, z = -y
    print("KINGPIN", cab_id, "cab", [0.0, round(kz - cc.z, 2), round(-(ky - cc.y), 2)], trl_id, "trailer", [0.0, round(kz - tc.z, 2), round(-(ky - tc.y), 2)])
    build(cab_id, cab_me, cab_w, cc)
    build(trl_id, trl_me, trl_w, tc)
    bpy.data.meshes.remove(me)
