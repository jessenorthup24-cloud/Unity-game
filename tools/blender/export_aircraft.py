# Exports aircraft from the Lowpoly Vehicle Mega Pack (Aircraft.blend) to one .glb each.
# Every part (wheels, props, gear) is merged into a single "Body" mesh: the gear never moves,
# Car finds where it touches the ground itself. The pack's planes sit at showcase angles, so
# each job gives the nose heading in Blender degrees (0 = +X, 90 = +Y); the export faces
# Blender +Y (= Godot -Z) with its origin on the ground under the middle of the plane.
# Prints the landing gear (front and rear contact rows) for VehicleCatalog's "gear" entry.
# Usage: python export_aircraft.py -- <pack dir> <out dir> <object>:<id>:<nose deg> ... [--top <png dir>]
import bpy, sys, os, math, mathutils

args = sys.argv[sys.argv.index("--") + 1:]
top_dir = None
if "--top" in args:
    i = args.index("--top")
    top_dir = args[i + 1]
    args = args[:i] + args[i + 2:]
pack, out = args[0], args[1]
os.makedirs(out, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(pack, "Aircraft.blend"), load_ui=False, use_scripts=False)

for job in args[2:]:
    obj_name, vid, nose = job.split(":")
    root = bpy.data.objects[obj_name]
    parts = [root] + [c for c in root.children_recursive if c.type == 'MESH']
    rot = mathutils.Matrix.Rotation(math.radians(90.0 - float(nose)), 4, 'Z')
    pts = []
    for o in parts:
        for v in o.data.vertices:
            pts.append(rot @ (o.matrix_world @ v.co))
    mn = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = mathutils.Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    M = mathutils.Matrix.Translation(-center) @ rot
    sc = bpy.data.scenes.new("Export_" + vid)
    objs = []
    for k, o in enumerate(parts):
        me = o.data.copy()
        me.transform(M @ o.matrix_world)
        ob = bpy.data.objects.new("Body" if k == 0 else "tmp%d" % k, me)
        sc.collection.objects.link(ob)
        objs.append(ob)
    body = objs[0]
    if len(objs) > 1:
        with bpy.context.temp_override(scene=sc, active_object=body, selected_editable_objects=objs, selected_objects=objs):
            bpy.ops.object.join()
    # landing gear: the lowest vertices, split into the front and rear rows of contacts
    vs = [v.co.copy() for v in body.data.vertices]
    low = [v for v in vs if v.z < 0.06]
    ys = sorted(v.y for v in low)
    gaps = [(ys[i + 1] - ys[i], i) for i in range(len(ys) - 1)]
    g, gi = max(gaps)
    cut = (ys[gi] + ys[gi + 1]) / 2
    front = [v for v in low if v.y > cut]
    rear = [v for v in low if v.y <= cut]

    def row(r):
        return (sum(v.y for v in r) / len(r), max(abs(v.x) for v in r))
    fy, fx = row(front)
    ry, rx = row(rear)
    # Godot: z = -y. gear = [front z, front half track, rear z, rear half track]
    print("GEAR", vid, [round(-fy, 2), round(fx, 2), round(-ry, 2), round(rx, 2)])
    path = os.path.join(out, vid + ".glb")
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_active_scene=True,
                                  export_apply=False, export_yup=True, export_texcoords=True,
                                  export_normals=True, export_materials='EXPORT',
                                  export_image_format='AUTO', export_extras=False,
                                  export_cameras=False, export_lights=False, export_animations=False)
    print("EXPORTED", vid, obj_name, "size", tuple(round(v, 2) for v in (mx - mn)), os.path.getsize(path) // 1024, "KB")
    if top_dir:
        os.makedirs(top_dir, exist_ok=True)
        sc.render.engine = 'CYCLES'
        sc.cycles.samples = 4
        sc.render.resolution_x = sc.render.resolution_y = 300
        w = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[1].default_value = 2.0
        sc.world = w
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = max(mx.x - mn.x, mx.y - mn.y) * 1.2
        cam.location = (0, 0, 60)
        sc.collection.objects.link(cam)
        sc.camera = cam
        sc.render.filepath = os.path.join(top_dir, vid + ".png")
        with bpy.context.temp_override(scene=sc):
            bpy.ops.render.render(write_still=True, scene=sc.name)
        cam.location = (60, 0, 1.5)
        cam.rotation_euler = (math.radians(90), 0, math.radians(90))
        sc.render.filepath = os.path.join(top_dir, vid + "_side.png")
        with bpy.context.temp_override(scene=sc):
            bpy.ops.render.render(write_still=True, scene=sc.name)
        bpy.data.objects.remove(cam)
    for o in list(sc.collection.objects):
        me = o.data
        bpy.data.objects.remove(o)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    bpy.data.scenes.remove(sc)
