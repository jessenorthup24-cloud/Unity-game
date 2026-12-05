# Poses a rigged character onto a bike/quad and exports the posed rider as a static glb in the
# vehicle's frame (Blender: front +Y, up +Z; origin on the ground under the vehicle).
# Usage: python rider.py -- <character.fbx> <texture dir> <vehicle.glb> <out.glb> <json pose> [preview dir]
# pose: {"hips": [x,y,z], "lean": deg, "grip": [x,y,z], "peg": [x,y,z], "head": deg, "elbow_out": m}
import bpy, sys, os, math, json, mathutils
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
fbx, texdir, vehicle, out, pose = args[0], args[1], args[2], args[3], json.loads(args[4])
preview = args[5] if len(args) > 5 else None

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=fbx)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH'][0]
for img in bpy.data.images:
    img.filepath = os.path.join(texdir, os.path.basename(img.filepath.replace("\\", "/")))
    img.reload()
    img.pack()

# face +Y (the character is authored facing -Y)
arm.rotation_euler = (math.radians(90), 0, math.radians(180))
bpy.context.view_layer.update()


def bone_world(name, tail=False):
    pb = arm.pose.bones[name]
    return arm.matrix_world @ (pb.tail if tail else pb.head)


# seat the pelvis
hips = Vector(pose["hips"])
arm.location += hips - bone_world("Hips")
bpy.context.view_layer.update()


def rotate_bone(name, axis_world, deg):
    """Rotates a pose bone about a world axis through its head (children follow)."""
    pb = arm.pose.bones[name]
    inv = arm.matrix_world.inverted()
    a = (inv.to_3x3() @ Vector(axis_world)).normalized()
    p = pb.head.copy()
    R = Matrix.Translation(p) @ Matrix.Rotation(math.radians(deg), 4, a) @ Matrix.Translation(-p)
    pb.matrix = R @ pb.matrix
    bpy.context.view_layer.update()


# hips/thighs first: sitting means the thighs swing forward ~80-90 deg (handled by leg IK),
# torso leans forward over the tank, head comes back up to look ahead
lean = pose.get("lean", 20.0)
side_axis = (1, 0, 0)   # +X is the rider's right; rotating about +X by +deg tips the top toward -Y
# forward lean = top toward +Y => negative rotation about +X
rotate_bone("Hips", side_axis, -pose.get("pelvis", 0.0))
rotate_bone("Spine", side_axis, -lean * 0.4)
rotate_bone("Spine1", side_axis, -lean * 0.3)
rotate_bone("Spine2", side_axis, -lean * 0.3)
rotate_bone("Neck", side_axis, (lean + pose.get("pelvis", 0.0)) * 0.45 + pose.get("head", 0.0) * 0.4)
rotate_bone("Head", side_axis, (lean + pose.get("pelvis", 0.0)) * 0.35 + pose.get("head", 0.0) * 0.6)

# IK targets
def empty(name, loc):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    return e


grip = Vector(pose["grip"])
peg = Vector(pose["peg"])
eo = pose.get("elbow_out", 0.35)
for side, pre in [(-1, "Left"), (1, "Right")]:
    # the rider's left is -X in this frame
    g = Vector((side * abs(grip.x), grip.y, grip.z))
    p = Vector((side * abs(peg.x), peg.y, peg.z + 0.07))
    sh = bone_world(pre + "Arm")
    tgt_a = empty(pre + "_grip", g)
    pole_a = empty(pre + "_elbow", Vector((side * (abs(sh.x) + eo), (sh.y + g.y) * 0.5 - 0.25, sh.z - 0.45)))
    c = arm.pose.bones[pre + "ForeArm"].constraints.new('IK')
    c.target = tgt_a
    c.pole_target = pole_a
    c.pole_angle = math.radians(pose.get("pole_arm", 30.0))
    c.chain_count = 2
    hip = bone_world(pre + "UpLeg")
    tgt_l = empty(pre + "_peg", p)
    pole_l = empty(pre + "_knee", Vector((side * (abs(hip.x) + pose.get("knee_out", 0.05)), hip.y + 0.9, hip.z + 0.1)))
    c = arm.pose.bones[pre + "Leg"].constraints.new('IK')
    c.target = tgt_l
    c.pole_target = pole_l
    c.pole_angle = math.radians(pose.get("pole_leg", 100.0))
    c.chain_count = 2
    # hands: curl the fingers around the grip, thumb under
    for f in ["Index", "Middle"]:
        for k in (1, 2, 3):
            pb = arm.pose.bones.get(f"{pre}Hand{f}{k}")
            if pb is not None:
                pb.rotation_mode = 'XYZ'
                pb.rotation_euler = (math.radians(pose.get("curl", 55.0)), 0, 0)
    for k in (1, 2):
        pb = arm.pose.bones.get(f"{pre}HandThumb{k}")
        if pb is not None:
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = (math.radians(20.0), 0, 0)
    # feet flat-ish on the pegs
    pb = arm.pose.bones[pre + "Foot"]
    pb.rotation_mode = 'XYZ'
    pb.rotation_euler = (math.radians(pose.get("foot", 15.0)), 0, 0)
bpy.context.view_layer.update()

# bake the posed mesh
dg = bpy.context.evaluated_depsgraph_get()
ev = body.evaluated_get(dg)
me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
me.transform(body.matrix_world)
rider = bpy.data.objects.new("Rider", me)
for m in body.data.materials:
    pass
sc = bpy.data.scenes.new("RiderExport")
sc.collection.objects.link(rider)
for k in ("LeftHand", "LeftForeArm", "LeftArm", "Spine", "Spine2", "Neck", "LeftLeg", "LeftFoot", "Head", "Hips"):
    print("  %-10s at %s" % (k, tuple(round(v, 3) for v in bone_world(k))))
mn = [min(v.co[i] for v in me.vertices) for i in range(3)]
mx = [max(v.co[i] for v in me.vertices) for i in range(3)]
print("rider bounds", [round(v, 3) for v in mn], [round(v, 3) for v in mx])

with bpy.context.temp_override(scene=sc):
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_active_scene=True, export_yup=True,
                              export_materials='EXPORT', export_image_format='AUTO', export_animations=False,
                              export_skins=False, export_cameras=False, export_lights=False)
if os.environ.get("NOPREVIEW"): sys.exit(0)
print("EXPORTED", out, os.path.getsize(out) // 1024, "KB")

if preview:
    # quick look: rider + vehicle from the side, front and 3/4
    bpy.ops.import_scene.gltf(filepath=vehicle)
    for o in list(bpy.context.scene.collection.objects):
        pass
    body.hide_render = True
    sc0 = bpy.context.scene
    if sc0.collection.objects.get('Rider') is None:
        sc0.collection.objects.link(rider)
    sc0.render.engine = 'BLENDER_WORKBENCH'
    sc0.display.shading.color_type = 'TEXTURE'
    sc0.render.resolution_x = 500
    sc0.render.resolution_y = 500
    cd = bpy.data.cameras.new("C")
    cam = bpy.data.objects.new("C", cd)
    sc0.collection.objects.link(cam)
    sc0.camera = cam
    os.makedirs(preview, exist_ok=True)
    tgt = Vector((0, 0, 0.85))
    rg = Vector((abs(grip.x), grip.y, grip.z))
    rp = Vector((abs(peg.x), peg.y, peg.z))
    for n, d, t, lens in [("side", (1, 0, 0.12), tgt, 70), ("front", (0.35, 1, 0.25), tgt, 70), ("back34", (-0.8, -1, 0.5), tgt, 70),
                    ("hand", (0.6, 0.5, 0.6), rg, 300), ("handtop", (0.2, -0.3, 1.0), rg, 300), ("leg", (1, 0.3, 0.1), (rp + Vector((0, 0, 0.3))), 160)]:
        dv = Vector(d).normalized()
        cam.location = Vector(t) + dv * 5.5
        cam.rotation_euler = (Vector(t) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc0.render.filepath = os.path.join(preview, n + ".png")
        bpy.ops.render.render(write_still=True)
