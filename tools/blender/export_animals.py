# Exports the animated animal pack (one .blend per animal) to glTF binaries for Godot.
#   blender -b --python export_animals.py -- <dir with Name.blend files> <out dir> [Name,Name...]
# Geometry-node modifiers (auto smooth) are applied, the armature stays a skin, and every action
# becomes an animation (Idle, Walk, Gallop, Eating, ...). Textures are not used: the materials
# are flat colors, which the game turns into its own shader.
import bpy, sys, os

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[0], args[1]
names = args[2].split(",") if len(args) > 2 else sorted(f[:-6] for f in os.listdir(src) if f.endswith(".blend"))
os.makedirs(out, exist_ok=True)

for name in names:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(src, name + ".blend"), load_ui=False, use_scripts=False)
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in bpy.data.objects:
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(False)
    for m in meshes:
        bpy.context.view_layer.objects.active = m
        for mod in list(m.modifiers):
            if mod.type != 'ARMATURE':
                try:
                    with bpy.context.temp_override(object=m, active_object=m):
                        bpy.ops.object.modifier_apply(modifier=mod.name)
                except Exception as e:
                    print("could not apply", name, mod.name, e)
                    m.modifiers.remove(mod)
    # materials are flat colors, but each has several outputs (one wired to a Diffuse BSDF the
    # exporter cannot read): keep one Principled BSDF with the viewport color, wired to one output
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        nt = mat.node_tree
        col = tuple(mat.diffuse_color)
        for n in list(nt.nodes):
            if n.type in ('OUTPUT_MATERIAL', 'BSDF_DIFFUSE', 'TEX_IMAGE', 'FRAME'):
                nt.nodes.remove(n)
        bsdf = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None) or nt.nodes.new('ShaderNodeBsdfPrincipled')
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = 0.9
        out_node = nt.nodes.new('ShaderNodeOutputMaterial')
        out_node.is_active_output = True
        nt.links.new(bsdf.outputs[0], out_node.inputs["Surface"])
    arm.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_skins=True,
                              export_animations=True, export_animation_mode='ACTIONS', export_apply=False,
                              export_yup=True, export_texcoords=False, export_normals=True,
                              export_def_bones=False, export_force_sampling=True, export_materials='EXPORT')
    print("exported", name, os.path.getsize(path), "bytes,", len(bpy.data.actions), "actions")
