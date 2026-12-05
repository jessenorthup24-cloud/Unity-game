# Exports chosen vehicles from the Lowpoly Vehicle Mega Pack .blend files to one .glb each.
# Each glb: a "Body" mesh with its origin on the ground under the vehicle's center, facing
# Blender +Y (= Godot -Z), plus "Wheel_<n>" children whose origins sit on the axle centers.
# Usage: python export_vehicles.py -- <pack dir> <out dir> <file>:<object>:<id> ...
import bpy, sys, os, math, mathutils

args = sys.argv[sys.argv.index("--") + 1:]
pack, out = args[0], args[1]
jobs = {}
for a in args[2:]:
    f, obj, vid = a.split(":")
    jobs.setdefault(f, []).append((obj, vid))
os.makedirs(out, exist_ok=True)


def world_bbox(objs):
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ mathutils.Vector(c))
    mn = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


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


for f, items in jobs.items():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(pack, f + ".blend"), load_ui=False, use_scripts=False)
    for obj_name, vid in items:
        root = bpy.data.objects[obj_name]
        parts = [root] + [c for c in root.children_recursive if c.type == 'MESH']
        mn, mx = world_bbox(parts)
        # some showcase models are slightly yawed: square them up using the axle centers
        rz90 = mathutils.Matrix.Rotation(math.radians(90), 4, 'Z')
        wl = [c for c in parts[1:] if "Wheel" in c.name]
        wc = []
        for w in wl:
            tmp = w.data.copy()
            tmp.transform(rz90 @ w.matrix_world)
            sp, fx, c, r = split_wheel(tmp)
            wc.append(c)
            bpy.data.meshes.remove(sp)
            if fx is not None:
                bpy.data.meshes.remove(fx)
            bpy.data.meshes.remove(tmp)
        phi = 0.0
        if len(wc) >= 2:
            mean_y = sum(c.y for c in wc) / len(wc)
            fr = [c for c in wc if c.y > mean_y]
            re = [c for c in wc if c.y <= mean_y]
            f = sum(fr, mathutils.Vector()) / len(fr)
            r_ = sum(re, mathutils.Vector()) / len(re)
            h = f - r_
            phi = math.atan2(-h.x, h.y)
            mid = (f + r_) / 2
        fix = mathutils.Matrix.Rotation(-phi, 4, 'Z')
        rot = fix @ rz90
        pts = []
        for o in parts:
            for cc in o.bound_box:
                pts.append(rot @ (o.matrix_world @ mathutils.Vector(cc)))
        mn2 = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx2 = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        cx = (fix @ mid).x if len(wc) >= 2 else (mn2.x + mx2.x) / 2
        center = mathutils.Vector((cx, (mn2.y + mx2.y) / 2, mn2.z))
        M = mathutils.Matrix.Translation(-center) @ rot
        yaw = phi
        print("  yaw fix %.2f deg" % math.degrees(yaw - 0.0))
        sc = bpy.data.scenes.new("Export_" + vid)
        body_me = root.data.copy()
        body_me.transform(M @ root.matrix_world)
        body = bpy.data.objects.new("Body", body_me)
        sc.collection.objects.link(body)
        wheels = [c for c in parts[1:] if "Wheel" in c.name]
        others = [c for c in parts[1:] if "Wheel" not in c.name]
        for o in others:
            # anything else (doors, props) is merged into the body
            me = o.data.copy()
            me.transform(M @ o.matrix_world)
            tmp = bpy.data.objects.new("tmp", me)
            sc.collection.objects.link(tmp)
            print("  merge extra part", o.name)
        info = []
        for i, w in enumerate(wheels):
            me = w.data.copy()
            me.transform(M @ w.matrix_world)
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
            a, b = mesh_bbox(spin_me)
            info.append((w.name, tuple(round(v, 3) for v in c), round(r, 3), round(b.x - a.x, 3), "fix" if fix_me is not None else ""))
        # merge extra parts into the body
        extra = [o for o in sc.collection.objects if o.name.startswith("tmp")]
        if extra:
            with bpy.context.temp_override(scene=sc, active_object=body, selected_editable_objects=[body] + extra, selected_objects=[body] + extra):
                bpy.ops.object.join()
        # export
        win = bpy.context.window
        if win is not None:
            win.scene = sc
        for o in bpy.context.view_layer.objects if win is not None else []:
            pass
        path = os.path.join(out, vid + ".glb")
        with bpy.context.temp_override(scene=sc):
            bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_active_scene=True,
                                      export_apply=False, export_yup=True, export_texcoords=True,
                                      export_normals=True, export_materials='EXPORT',
                                      export_image_format='AUTO', export_extras=False,
                                      export_cameras=False, export_lights=False, export_animations=False)
        bmn, bmx = mesh_bbox(body.data)
        print("EXPORTED", vid, obj_name, "size", tuple(round(v, 2) for v in (bmx - bmn)), os.path.getsize(path) // 1024, "KB")
        for w in info:
            print("   wheel", w)
        # free the names (Body, Wheel_n) for the next vehicle
        for o in list(sc.collection.objects):
            me = o.data
            bpy.data.objects.remove(o)
            if me is not None and me.users == 0:
                bpy.data.meshes.remove(me)
        bpy.data.scenes.remove(sc)
