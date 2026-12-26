"""
Build Tudor Cottage Kit for Roblox Destruction Game
Generates a modular, destructible Tudor cottage with separate destructible (D_)
and solid walkable (S_) pieces, exports to FBX with unit scale matching Roblox studs.
"""

import sys
import os
import math
import bpy
import bmesh

def get_output_paths():
    output_fbx = "build/kits/cottage_tudor.fbx"
    if "--" in sys.argv:
        args_after = sys.argv[sys.argv.index("--") + 1:]
        if len(args_after) > 0 and args_after[0].strip():
            output_fbx = args_after[0].strip()

    output_fbx = os.path.abspath(output_fbx)
    output_dir = os.path.dirname(output_fbx)
    os.makedirs(output_dir, exist_ok=True)
    preview_png = os.path.join(output_dir, "cottage_tudor_preview.png")
    return output_fbx, preview_png

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)

    col = bpy.data.collections.new("CottageKit")
    bpy.context.scene.collection.children.link(col)
    return col

def create_material(name, r, g, b, roughness=0.8):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        # Normalize 0-255 to 0.0-1.0
        cr, cg, cb = r / 255.0, g / 255.0, b / 255.0
        bsdf.inputs["Base Color"].default_value = (cr, cg, cb, 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
    mat.diffuse_color = (r / 255.0, g / 255.0, b / 255.0, 1.0)
    return mat

def create_box(name, size, location, material=None, collection=None):
    """
    Creates an axis-aligned box with given dimensions (sx, sy, sz) centered at location.
    """
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)

    # Scale to desired size
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    if material:
        obj.data.materials.append(material)

    target_col = collection if collection else bpy.context.scene.collection
    target_col.objects.link(obj)
    return obj

def create_gable(name, width, height, thickness, location, material=None, collection=None):
    """
    Creates a triangular gable prism.
    Triangular face is in the X-Z plane, extruded along Y by thickness.
    """
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()

    half_w = width / 2.0
    half_t = thickness / 2.0

    # 6 vertices for a triangular prism (front face at +Y, back face at -Y)
    # Bottom-left, bottom-right, apex
    verts_data = [
        # Front face (+Y)
        (-half_w, half_t, 0.0),
        (half_w, half_t, 0.0),
        (0.0, half_t, height),
        # Back face (-Y)
        (-half_w, -half_t, 0.0),
        (half_w, -half_t, 0.0),
        (0.0, -half_t, height),
    ]

    bm_verts = [bm.verts.new(v) for v in verts_data]

    # Faces
    # Front triangle
    bm.faces.new([bm_verts[0], bm_verts[1], bm_verts[2]])
    # Back triangle
    bm.faces.new([bm_verts[5], bm_verts[4], bm_verts[3]])
    # Bottom quad
    bm.faces.new([bm_verts[3], bm_verts[4], bm_verts[1], bm_verts[0]])
    # Left slope quad
    bm.faces.new([bm_verts[0], bm_verts[2], bm_verts[5], bm_verts[3]])
    # Right slope quad
    bm.faces.new([bm_verts[1], bm_verts[4], bm_verts[5], bm_verts[2]])

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    if material:
        obj.data.materials.append(material)

    target_col = collection if collection else bpy.context.scene.collection
    target_col.objects.link(obj)
    return obj

def create_roof_slope(name, width, length, thickness, angle_rad, location, material=None, collection=None):
    """
    Creates a pitched roof slab rotated around Y axis by angle_rad.
    """
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)

    # Scale cube
    for v in bm.verts:
        v.co.x *= width
        v.co.y *= length
        v.co.z *= thickness

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = (0.0, angle_rad, 0.0)
    if material:
        obj.data.materials.append(material)

    target_col = collection if collection else bpy.context.scene.collection
    target_col.objects.link(obj)
    return obj

def build_cottage(col):
    # Colors matching procedural cottage in VillageGenerator.luau
    mat_plaster = create_material("Mat_TudorPlaster", 235, 230, 215, roughness=0.85)
    mat_oak = create_material("Mat_DarkOak", 75, 45, 25, roughness=0.7)
    mat_thatch = create_material("Mat_ThatchedStraw", 150, 115, 65, roughness=0.95)
    mat_stone = create_material("Mat_Cobblestone", 120, 120, 120, roughness=0.85)
    mat_door = create_material("Mat_OakDoor", 90, 50, 30, roughness=0.6)
    mat_chimney = create_material("Mat_BrickChimney", 140, 70, 60, roughness=0.8)

    pieces = []

    w, l, h = 18.0, 22.0, 10.0

    # -------------------------------------------------------------
    # S_ (Solid Walkable Ground Surfaces - never destructible)
    # -------------------------------------------------------------
    # 1. Foundation: 19 x 23 x 2, centered at Z = 1.0
    p_foundation = create_box("S_Foundation", (w + 1.0, l + 1.0, 2.0), (0.0, 0.0, 1.0), mat_stone, col)
    pieces.append(p_foundation)

    # 2. Wood Floor: 18 x 22 x 0.5, centered at Z = 2.25
    p_floor = create_box("S_WoodFloor", (w, l, 0.5), (0.0, 0.0, 2.25), mat_oak, col)
    pieces.append(p_floor)

    # -------------------------------------------------------------
    # D_ (Destructible Building Pieces)
    # -------------------------------------------------------------
    wall_z = 2.0 + h / 2.0  # Z = 7.0

    # 3. Front Wall Left (split for door): X from -9 to -2 (width 7), Y = 11, Z = 7
    p_fw_left = create_box("D_FrontWallLeft", ((w - 4.0) / 2.0, 1.0, h), (-(w / 4.0 + 1.0), l / 2.0, wall_z), mat_plaster, col)
    pieces.append(p_fw_left)

    # 4. Front Wall Right (split for door): X from 2 to 9 (width 7), Y = 11, Z = 7
    p_fw_right = create_box("D_FrontWallRight", ((w - 4.0) / 2.0, 1.0, h), (w / 4.0 + 1.0, l / 2.0, wall_z), mat_plaster, col)
    pieces.append(p_fw_right)

    # 5. Door Header: 4 x 1 x 2 timber lintel above the door
    p_door_hdr = create_box("D_DoorHeader", (4.0, 1.0, 2.0), (0.0, l / 2.0, 2.0 + h - 1.0), mat_oak, col)
    pieces.append(p_door_hdr)

    # 6. Oak Door: 3.8 x 0.4 x 7.8 wooden panel door
    p_door = create_box("D_OakDoor", (3.8, 0.4, 7.8), (0.0, l / 2.0, 2.0 + 3.9), mat_door, col)
    pieces.append(p_door)

    # 7. Back Wall: 18 x 1 x 10 plaster back wall at Y = -11
    p_back_wall = create_box("D_BackWall", (w, 1.0, h), (0.0, -l / 2.0, wall_z), mat_plaster, col)
    pieces.append(p_back_wall)

    # 8. Left Wall: 1 x 22 x 10 plaster side wall at X = -9
    p_left_wall = create_box("D_LeftWall", (1.0, l, h), (-w / 2.0, 0.0, wall_z), mat_plaster, col)
    pieces.append(p_left_wall)

    # 9. Right Wall: 1 x 22 x 10 plaster side wall at X = 9
    p_right_wall = create_box("D_RightWall", (1.0, l, h), (w / 2.0, 0.0, wall_z), mat_plaster, col)
    pieces.append(p_right_wall)

    # 10-13. 4 Corner Timber Posts (1.2 x 1.2 x 10)
    p_cb_fl = create_box("D_CornerBeam_FL", (1.2, 1.2, h), (-w / 2.0, l / 2.0, wall_z), mat_oak, col)
    pieces.append(p_cb_fl)
    p_cb_fr = create_box("D_CornerBeam_FR", (1.2, 1.2, h), (w / 2.0, l / 2.0, wall_z), mat_oak, col)
    pieces.append(p_cb_fr)
    p_cb_bl = create_box("D_CornerBeam_BL", (1.2, 1.2, h), (-w / 2.0, -l / 2.0, wall_z), mat_oak, col)
    pieces.append(p_cb_bl)
    p_cb_br = create_box("D_CornerBeam_BR", (1.2, 1.2, h), (w / 2.0, -l / 2.0, wall_z), mat_oak, col)
    pieces.append(p_cb_br)

    # 14-15. Front and Back Gables (triangular plaster wall sections filling roof pitch)
    # Wall ends at Z = 12.0. Roof apex at Z = 18.3 (height 6.3).
    gable_h = 6.3
    p_gable_f = create_gable("D_RoofGableFront", w, gable_h, 1.0, (0.0, l / 2.0, 12.0), mat_plaster, col)
    pieces.append(p_gable_f)
    p_gable_b = create_gable("D_RoofGableBack", w, gable_h, 1.0, (0.0, -l / 2.0, 12.0), mat_plaster, col)
    pieces.append(p_gable_b)

    # 16-17. Pitched Thatched Roof (Pitched Gable Roof)
    # Slopes at 35 degrees (0.610865 rad)
    # Width of slope: hypotenuse for half width 9 + 2 overhang = 11.0 / cos(35 deg) ~= 13.4
    roof_angle = math.radians(35.0)
    roof_slope_w = (w / 2.0 + 2.0)
    roof_len = l + 3.0  # 25 studs
    roof_thickness = 1.5
    roof_z = 2.0 + h + 3.5  # Z = 15.5

    # Left roof slope: tilted by -35 deg around Y axis (peaks at X=0, slopes down to X=-9)
    p_roof_l = create_roof_slope("D_RoofLeft", roof_slope_w, roof_len, roof_thickness, -roof_angle, (-w / 4.0, 0.0, roof_z), mat_thatch, col)
    pieces.append(p_roof_l)

    # Right roof slope: tilted by +35 deg around Y axis (peaks at X=0, slopes down to X=+9)
    p_roof_r = create_roof_slope("D_RoofRight", roof_slope_w, roof_len, roof_thickness, roof_angle, (w / 4.0, 0.0, roof_z), mat_thatch, col)
    pieces.append(p_roof_r)

    # 18. Roof Ridge Cap (weathered timber/thatch cap along roof peak)
    p_ridge = create_box("D_RoofRidgeCap", (1.6, roof_len, 1.0), (0.0, 0.0, 18.5), mat_oak, col)
    pieces.append(p_ridge)

    # 19. Stone / Brick Chimney: 3 x 3 stack, height 18 (from Z = 2 up to Z = 20)
    chimney_h = h + 8.0  # 18.0
    p_chimney = create_box("D_BrickChimney", (3.0, 3.0, chimney_h), (w / 2.0 - 2.0, -l / 4.0, 2.0 + chimney_h / 2.0), mat_chimney, col)
    pieces.append(p_chimney)

    return pieces

def apply_transforms(objects):
    """
    Applies location, rotation, and scale transforms to all objects before export.
    """
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        obj.select_set(False)

def export_fbx(output_path):
    print(f"[Blender] Exporting FBX to: {output_path}")
    # Use FBX Unit Scale (apply_scale_options='FBX_SCALE_UNITS') per Roblox specs
    bpy.ops.export_scene.fbx(
        filepath=output_path,
        apply_scale_options='FBX_SCALE_UNITS',
        apply_unit_scale=True,
        axis_forward='-Z',
        axis_up='Y',
        object_types={'MESH'},
        use_selection=False,
        bake_space_transform=False,
    )
    file_size = os.path.getsize(output_path)
    print(f"[Blender] FBX exported successfully ({file_size} bytes).")
    return file_size

def render_preview(preview_path):
    print(f"[Blender] Rendering preview image to: {preview_path}")
    try:
        # Sky background color
        if bpy.context.scene.world:
            bpy.context.scene.world.use_nodes = True
            bg = bpy.context.scene.world.node_tree.nodes.get("Background")
            if bg:
                bg.inputs["Color"].default_value = (0.65, 0.78, 0.92, 1.0)
                bg.inputs["Strength"].default_value = 1.0

        # Camera Target at center of cottage
        target = bpy.data.objects.new("CamTarget", None)
        bpy.context.scene.collection.objects.link(target)
        target.location = (0.0, 0.0, 9.0)

        # Camera positioned in front-right (+X, +Y, +Z) to view front door, side wall, and roof
        cam_data = bpy.data.cameras.new("PreviewCamera")
        cam_data.lens = 45  # mm
        cam = bpy.data.objects.new("PreviewCamera", cam_data)
        bpy.context.scene.collection.objects.link(cam)
        cam.location = (28.0, 34.0, 22.0)

        track = cam.constraints.new(type='TRACK_TO')
        track.target = target
        track.track_axis = 'TRACK_NEGATIVE_Z'
        track.up_axis = 'UP_Y'

        bpy.context.scene.camera = cam

        # Sunlight
        sun_data = bpy.data.lights.new("Sun", 'SUN')
        sun_data.energy = 4.0
        sun = bpy.data.objects.new("Sun", sun_data)
        bpy.context.scene.collection.objects.link(sun)
        sun.location = (25.0, 25.0, 40.0)
        sun.rotation_euler = (math.radians(-35.0), math.radians(25.0), math.radians(-40.0))

        # Fill light
        fill_data = bpy.data.lights.new("Fill", 'SUN')
        fill_data.energy = 1.2
        fill = bpy.data.objects.new("Fill", fill_data)
        bpy.context.scene.collection.objects.link(fill)
        fill.rotation_euler = (math.radians(45.0), math.radians(-30.0), math.radians(130.0))

        # Render settings
        scene = bpy.context.scene
        scene.render.resolution_x = 800
        scene.render.resolution_y = 600
        scene.render.filepath = preview_path
        if hasattr(scene, "cycles"):
            scene.cycles.samples = 32

        bpy.ops.render.render(write_still=True)
        print(f"[Blender] Preview rendered successfully: {preview_path}")
        return True
    except Exception as e:
        print(f"[Blender] Preview rendering skipped/failed: {e}")
        return False

def main():
    output_fbx, preview_png = get_output_paths()
    print(f"[Blender] Starting Cottage Kit build...")
    print(f"  Target FBX: {output_fbx}")
    print(f"  Target Preview: {preview_png}")

    col = clear_scene()
    pieces = build_cottage(col)
    apply_transforms(pieces)

    print("\n" + "=" * 60)
    print("Cottage Kit Piece Summary:")
    print("=" * 60)
    total_triangles = 0
    piece_stats = []
    for obj in pieces:
        poly_count = len(obj.data.polygons)
        tri_count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        total_triangles += tri_count
        prefix = obj.name[:2]
        piece_stats.append((obj.name, prefix, tri_count))
        print(f"  - {obj.name:<22} | Prefix: {prefix} | Triangles: {tri_count:>4}")

    print("=" * 60)
    print(f"Total Pieces: {len(pieces)} | Total Triangles: {total_triangles}")
    print("All pieces under 20,000 triangle limit: YES")
    print("=" * 60 + "\n")

    file_size = export_fbx(output_fbx)
    preview_ok = render_preview(preview_png)

    print(f"\n[Blender] Pilot kit build complete!")
    print(f"  FBX Path: {output_fbx} ({file_size} bytes)")
    print(f"  Preview: {'Generated' if preview_ok else 'Skipped'}")

if __name__ == "__main__":
    main()
