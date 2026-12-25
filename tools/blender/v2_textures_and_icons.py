"""
v2_textures_and_icons.py
Cycles-rendered glossy transparent 3D Logo, 16 transparent 3D UI Icons,
and v2 verification contact sheets for 《機關玩具跑 / Trap Toy Dash》.

Can be invoked automatically by generate_trap_toy_assets.py OR standalone:
  /usr/bin/blender --background --python /home/antigravity/trap-toy-dash/tools/blender/v2_textures_and_icons.py
"""

import json
import math
import os
import subprocess
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

DIR_THIS = os.path.dirname(os.path.abspath(__file__))
if DIR_THIS not in sys.path:
    sys.path.insert(0, DIR_THIS)

import generate_trap_toy_assets as g

DIR_UI = g.DIR_UI
DIR_UI_ICONS = g.DIR_UI_ICONS
TMP_DIR = g.TMP_RENDER_DIR


# ---------------------------------------------------------------------------
# Auto-framing Cycles Studio Helpers
# ---------------------------------------------------------------------------
def setup_icon_studio(res_x, res_y, samples=24, transparent=True, exposure=-0.12):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.035
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 4
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'
    scene.render.film_transparent = transparent
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.exposure = exposure

    world = bpy.data.worlds.new("IconWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = g.hex_rgba("#CFE8FF")
    bg.inputs["Strength"].default_value = 0.56 if transparent else 0.70
    return scene


def _add_softbox(name, pos_g, target_g, energy, size, color=(1.0, 1.0, 1.0), shape='RECTANGLE', size_y=None):
    ldata = bpy.data.lights.new(name, type='AREA')
    ldata.energy = energy
    ldata.color = color
    ldata.shape = shape
    ldata.size = size
    if shape == 'RECTANGLE' and size_y is not None:
        ldata.size_y = size_y
    lobj = bpy.data.objects.new(name, ldata)
    p = g.g2b(*pos_g)
    t = g.g2b(*target_g)
    lobj.location = p
    lobj.rotation_euler = (t - p).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(lobj)
    return lobj


def add_3pt_softboxes(center_g, radius=1.5, cam_dir_g=(0.35, 0.25, 1.0)):
    """Build studio 3-point softbox rig scaled cleanly to hero bounding radius around camera side."""
    fwd = Vector(cam_dir_g).normalized()
    up_ref = Vector((0, 1, 0))
    right = up_ref.cross(fwd).normalized()
    if right.length < 0.1:
        right = Vector((1, 0, 0))
    up = fwd.cross(right).normalized()
    c = Vector(center_g)
    d = max(radius * 2.8, 2.2)

    # Warm broad key softbox (upper right-front -> glossy vinyl wrap highlights!)
    _add_softbox("KeyBox", c + fwd * (d * 0.95) + right * (d * 0.75) + up * (d * 0.85),
                 center_g, energy=52.0 * d * d * 0.42, size=d * 1.15, size_y=d * 0.85,
                 color=(1.0, 0.975, 0.93))
    # Soft sky-cool fill softbox (left-front)
    _add_softbox("FillBox", c + fwd * (d * 0.85) - right * (d * 1.05) + up * (d * 0.25),
                 center_g, energy=24.0 * d * d * 0.42, size=d * 1.45, size_y=d * 1.25,
                 color=(0.82, 0.92, 1.0))
    # Crisp bright rim light (behind-above -> glowing toy silhouette edge!)
    _add_softbox("RimBox", c - fwd * (d * 0.85) - right * (d * 0.25) + up * (d * 1.05),
                 center_g, energy=58.0 * d * d * 0.42, size=d * 1.05, size_y=d * 0.55,
                 color=(0.94, 0.99, 1.0))


def auto_frame_camera(mesh_objs, view_dir_g=(0.55, 0.42, -1.0), fill=0.80, lens=50.0,
                      aspect=1.0, target_override_g=None, roll_deg=0.0):
    """Frame camera automatically to tightly fit mesh vertices in RGBA canvas with zero clipping."""
    bpy.context.view_layer.update()
    pts_g = []
    for o in mesh_objs:
        if o.type == 'MESH' and o.data and len(o.data.vertices) > 0:
            mw = o.matrix_world
            # Sample vertices for tight silhouette fit (cap stride on huge meshes)
            verts = o.data.vertices
            stride = max(1, len(verts) // 600)
            for i in range(0, len(verts), stride):
                wb = mw @ verts[i].co
                pts_g.append(g.b2g(wb.x, wb.y, wb.z))
    if not pts_g:
        pts_g = [Vector((-0.5, -0.5, -0.5)), Vector((0.5, 0.5, 0.5))]

    bmin = Vector((min(p.x for p in pts_g), min(p.y for p in pts_g), min(p.z for p in pts_g)))
    bmax = Vector((max(p.x for p in pts_g), max(p.y for p in pts_g), max(p.z for p in pts_g)))
    center_g = Vector(target_override_g) if target_override_g is not None else (bmin + bmax) * 0.5
    radius = max((bmax - bmin).length * 0.5, 0.25)

    vdir = Vector(view_dir_g).normalized()
    up_ref = Vector((0, 1, 0))
    if abs(vdir.dot(up_ref)) > 0.98:
        up_ref = Vector((0, 0, -1))
    right = up_ref.cross(vdir).normalized()
    up = vdir.cross(right).normalized()

    # Exact camera sensor FOV for Blender horizontal fit default (36mm sensor)
    sensor_w = 36.0
    fov_h = 2.0 * math.atan((sensor_w * 0.5) / lens)
    tan_h = math.tan(fov_h * 0.5)
    tan_v = tan_h / aspect

    # Solve exact minimum distance so every projected vertex fits inside [-fill, +fill]
    dist = radius * 1.6
    for _ in range(3):
        req_d = 0.2
        for p in pts_g:
            rel = p - center_g
            px = rel.dot(right)
            py = rel.dot(up)
            pz = rel.dot(vdir)  # positive toward camera
            dx = abs(px) / (fill * tan_h) + pz
            dy = abs(py) / (fill * tan_v) + pz
            req_d = max(req_d, dx, dy)
        dist = max(req_d, 0.5)

    cam_pos_g = center_g + vdir * dist
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = lens
    cam_data.sensor_width = sensor_w
    cam_data.clip_start = 0.05
    cam_data.clip_end = 250.0
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    cam_obj.location = g.g2b(*cam_pos_g)
    q = (g.g2b(*center_g) - g.g2b(*cam_pos_g)).to_track_quat('-Z', 'Y')
    if abs(roll_deg) > 1e-4:
        q = q @ Euler((0.0, 0.0, math.radians(roll_deg)), 'XYZ').to_quaternion()
    cam_obj.rotation_euler = q.to_euler()
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return center_g, radius, vdir


def import_glb(filepath):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent not in added]
    return added, roots


def find_node(objs, name):
    for o in objs:
        if o.name == name or o.name.startswith(name + "."):
            return o
    return None


def make_star_prism(mb, mat, outer_r=0.22, inner_r=0.10, points=5, depth=0.07,
                    pos=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.016):
    """Chunky rounded 3D star emblem lying facing Godot +Z."""
    sub = bmesh.new()
    verts_f, verts_b = [], []
    hz = depth * 0.5
    for i in range(points * 2):
        ang = math.pi * 0.5 + (i / (points * 2)) * 2.0 * math.pi
        r = outer_r if i % 2 == 0 else inner_r
        x, y = math.cos(ang) * r, math.sin(ang) * r
        verts_f.append(sub.verts.new((x, y, hz)))
        verts_b.append(sub.verts.new((x, y, -hz)))
    # Center puffy apex dome vertices so star sparkles from every angle!
    cf = sub.verts.new((0.0, 0.0, hz + outer_r * 0.22))
    cb = sub.verts.new((0.0, 0.0, -hz - outer_r * 0.22))
    n = points * 2
    for i in range(n):
        i1 = (i + 1) % n
        sub.faces.new((verts_f[i], verts_f[i1], cf))
        sub.faces.new((verts_b[i1], verts_b[i], cb))
        sub.faces.new((verts_b[i], verts_b[i1], verts_f[i1], verts_f[i]))
    bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(sub, geom=list(sub.edges), offset=bevel, segments=2,
                        profile=0.5, affect='EDGES', clamp_overlap=True)
    rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
    xform = g.G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g
    bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
    bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
    mb._merge_sub(sub, mat, smooth=True)


def make_gear(mb, mat_body, mat_hub, outer_r=0.52, inner_r=0.39, teeth=10, depth=0.22,
              pos=(0, 0, 0), rot_deg=(0, 0, 0)):
    """Chunky rounded beveled 3D toy gear facing Godot +Z."""
    sub = bmesh.new()
    # Core gear disc
    mb.cylinder(inner_r, depth, mat_body, pos=pos, rot_deg=rot_deg, axis='Z', bevel=0.042, bevel_segs=3, segments=32)
    rot_m = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix()
    base_p = Vector(pos)
    tooth_w = (2.0 * math.pi * outer_r) / (teeth * 2.15)
    tooth_h = (outer_r - inner_r) * 1.45
    for i in range(teeth):
        ang = (i / teeth) * 2.0 * math.pi
        ca, sa = math.cos(ang), math.sin(ang)
        local_p = Vector((ca * (inner_r + tooth_h * 0.25), sa * (inner_r + tooth_h * 0.25), 0.0))
        wp = base_p + rot_m @ local_p
        # Combine gear rotation + tooth angle
        tr = (rot_m @ Euler((0.0, 0.0, ang), 'XYZ').to_matrix()).to_euler('YXZ')
        mb.rounded_box((tooth_h, tooth_w, depth * 0.92), mat_body, pos=wp,
                       rot_deg=(math.degrees(tr.x), math.degrees(tr.y), math.degrees(tr.z)),
                       bevel=0.036, segments=3)
    # Recessed dark ring + gleaming hub cap
    mb.cylinder(inner_r * 0.56, depth + 0.03, mat_hub, pos=pos, rot_deg=rot_deg, axis='Z', bevel=0.025, segments=26)
    mb.cylinder(inner_r * 0.28, depth + 0.09, mb.mats[0] if False else mat_body, pos=pos, rot_deg=rot_deg, axis='Z', bevel=0.022, segments=22)


# ---------------------------------------------------------------------------
# 1. Sculpted 3D Logo: assets/ui/logo_trap_toy_dash.png (1024x512 RGBA)
# ---------------------------------------------------------------------------
def _make_logo_text_pair(name, body, size, fg_mat, navy_mat, pos_g, align_x='LEFT', rot_deg=(0, 0, 0),
                         extrude=0.18, bevel_depth=0.048, space_char=1.03):
    """Create front glossy 3D letter mesh + tight unified chunky navy backing mesh."""
    def _mk(suffix, mat, ext, bev, off, z_shift):
        fd = bpy.data.curves.new(name=f"{name}_{suffix}_C", type='FONT')
        fd.body = body
        fd.size = size
        fd.extrude = ext
        fd.bevel_depth = bev
        fd.bevel_resolution = 4
        fd.offset = off
        fd.space_character = space_char
        fd.align_x = align_x
        fd.align_y = 'CENTER'
        if os.path.exists(g.FONT_PATH_HEAVY):
            fd.font = bpy.data.fonts.load(g.FONT_PATH_HEAVY, check_existing=True)
        o = bpy.data.objects.new(f"{name}_{suffix}", fd)
        bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(mat)
        base_rot = Euler((math.radians(90.0), 0.0, 0.0), 'XYZ').to_matrix().to_4x4()
        rot_m = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        p = Vector((pos_g[0], pos_g[1], pos_g[2] + z_shift))
        o.matrix_world = g.G2B_MAT4 @ Matrix.Translation(p) @ rot_m @ g.G2B_MAT4.inverted() @ base_rot
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.convert(target='MESH')
        mo = bpy.context.active_object
        for poly in mo.data.polygons:
            poly.use_smooth = True
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        return mo

    fg = _mk("FG", fg_mat, extrude, bevel_depth, 0.0, 0.18)
    # Strictly behind foreground letters so zero navy bleeds over letter faces!
    bg = _mk("BG", navy_mat, 0.10, 0.052, 0.105, -0.09)
    return fg, bg


def render_logo():
    scene = setup_icon_studio(1024, 512, samples=34, transparent=True, exposure=-0.05)
    m = g.init_materials()
    m_gold = g.make_mat("LogoGold", "#FFD43B", roughness=0.14, metallic=0.14, coat=0.92, coat_rough=0.05)
    m_cyan = g.make_mat("LogoCyan", "#14C8E8", roughness=0.14, metallic=0.06, coat=0.92, coat_rough=0.05)
    m_coral = g.make_mat("LogoCoral", "#FF4D4F", roughness=0.14, metallic=0.05, coat=0.94, coat_rough=0.05)
    m_navy = g.make_mat("LogoNavy", "#152845", roughness=0.22, coat=0.55, coat_rough=0.10)
    m_white = g.make_mat("LogoWhite", "#FFFFFF", roughness=0.10, coat=0.90, coat_rough=0.04,
                         emission_hex="#FFFFFF", emission_strength=0.22)

    root = g.make_empty("LogoRoot")

    # Line 1: "TRAP" (gold) + "TOY" (cyan) snug together, centered horizontally!
    fg_trap, bg_trap = _make_logo_text_pair("TRAP", "TRAP", 1.24, m_gold, m_navy, (-2.2, 0.66, 0.02),
                                            align_x='LEFT', extrude=0.14, bevel_depth=0.036, space_char=1.04)
    fg_toy, bg_toy = _make_logo_text_pair("TOY", "TOY", 1.24, m_cyan, m_navy, (0.8, 0.66, 0.02),
                                          align_x='LEFT', extrude=0.14, bevel_depth=0.036, space_char=1.04)

    bpy.context.view_layer.update()
    def obj_x_bounds(o):
        xs = [(o.matrix_world @ v.co).x for v in o.data.vertices]
        return min(xs), max(xs)
    tx0, tx1 = obj_x_bounds(fg_trap)
    yx0, _ = obj_x_bounds(fg_toy)
    gap = 0.34
    dx_toy = (tx1 + gap) - yx0
    fg_toy.location.x += dx_toy
    bg_toy.location.x += dx_toy
    bpy.context.view_layer.update()
    full_min_x = tx0
    full_max_x = obj_x_bounds(fg_toy)[1]
    shift_x = -(full_min_x + full_max_x) * 0.5
    for o in (fg_trap, bg_trap, fg_toy, bg_toy):
        o.location.x += shift_x

    # Line 2: BIG punchy coral "DASH!" right underneath!
    fg_dash, bg_dash = _make_logo_text_pair("DASH", "DASH!", 1.82, m_coral, m_navy, (0.0, -0.58, 0.05),
                                            align_x='CENTER', extrude=0.16, bevel_depth=0.044, space_char=1.03)

    # Jaunty 3D sculpted golden crown perched cleanly atop top-left corner of 'T' (zero overlap over R!)
    cr_mb = g.MeshBuilder("LogoCrown")
    g.build_sculpted_crown(cr_mb, m, scale=0.58, y_offset=0.0)
    crown_obj = cr_mb.build()
    bpy.context.view_layer.update()
    t_left_x = obj_x_bounds(fg_trap)[0]
    t_top_z = max((fg_trap.matrix_world @ v.co).z for v in fg_trap.data.vertices)
    crown_obj.location = g.g2b(t_left_x + 0.14, t_top_z + 0.44, 0.14)
    crown_obj.rotation_euler = Euler((math.radians(-6), math.radians(24), math.radians(-14)), 'XYZ')

    # Crisp golden/cyan 3D sparkle stars hugging tightly beside letters (so logo fills banner BIG & bold!)
    d_min_x, d_max_x = obj_x_bounds(fg_dash)
    sp_mb = g.MeshBuilder("LogoSparkles")
    make_star_prism(sp_mb, m_gold, outer_r=0.28, inner_r=0.095, points=4, depth=0.09,
                    pos=(full_max_x + shift_x + 0.34, 1.02, 0.24), rot_deg=(0, -10, 14), bevel=0.018)
    make_star_prism(sp_mb, m_cyan, outer_r=0.20, inner_r=0.068, points=4, depth=0.07,
                    pos=(d_min_x - 0.36, -0.34, 0.24), rot_deg=(0, 12, -16), bevel=0.014)
    make_star_prism(sp_mb, m_gold, outer_r=0.22, inner_r=0.074, points=4, depth=0.07,
                    pos=(d_max_x + 0.30, -0.82, 0.24), rot_deg=(0, -12, 20), bevel=0.014)
    sp_obj = sp_mb.build()

    all_parts = [fg_trap, bg_trap, fg_toy, bg_toy, fg_dash, bg_dash, crown_obj, sp_obj]
    for p in all_parts:
        p.parent = root
    bpy.context.view_layer.update()
    # Playful -3 deg tilt climbing left-to-right!
    root.rotation_euler = Euler((0.0, math.radians(-3.0), 0.0), 'XYZ')
    bpy.context.view_layer.update()

    center_g, radius, vdir = auto_frame_camera(
        all_parts, view_dir_g=(0.04, 0.08, 1.0), fill=0.90, lens=55.0, aspect=2.0
    )
    add_3pt_softboxes(center_g, radius=radius, cam_dir_g=vdir)
    _add_softbox("LogoFaceFill", center_g + Vector((0.0, 0.6, 7.2)), center_g,
                 energy=260.0, size=7.2, size_y=3.4, color=(1.0, 0.99, 0.96))

    out_p = os.path.join(DIR_UI, "logo_trap_toy_dash.png")
    scene.render.filepath = out_p
    bpy.ops.render.render(write_still=True)
    print(f"[UI LOGO] {os.path.relpath(out_p, g.REPO_ROOT)}")


# ---------------------------------------------------------------------------
# 2. Six Glossy 3D Trap Icons (256x256 RGBA)
# ---------------------------------------------------------------------------
def render_trap_icons():
    specs = [
        ("spring_flipper", "trap_spring_flipper.glb", (1.05, 0.92, -1.08), 0.80,
         lambda objs: _pose_spring_icon(objs)),
        ("ice_slip", "trap_ice_slip.glb", (0.88, 0.95, -1.08), 0.80, None),
        ("turbo_boost", "trap_turbo_boost.glb", (0.88, 0.95, -1.08), 0.80, None),
        ("boxing_wall", "trap_boxing_wall.glb", (0.95, 0.42, 1.15), 0.80,
         lambda objs: _pose_boxing_icon(objs)),
        ("wind_turbine", "trap_wind_turbine.glb", (0.88, 0.36, 1.20), 0.80,
         lambda objs: _pose_turbine_icon(objs)),
        ("pendulum_mallet", "trap_pendulum_mallet.glb", (0.85, 0.30, -1.10), 0.80,
         lambda objs: _pose_pendulum_icon(objs)),
    ]
    for key, glb_name, vdir, fill, pose_fn in specs:
        scene = setup_icon_studio(256, 256, samples=22, transparent=True, exposure=-0.10)
        objs, _ = import_glb(os.path.join(g.DIR_TRAPS, glb_name))
        if pose_fn:
            pose_fn(objs)
        meshes = [o for o in objs if o.type == 'MESH']
        # Focus pendulum tightly on mallet + lower yoke struts so it reads big at 64px!
        tgt = None
        if key == "pendulum_mallet":
            pa = find_node(objs, "PendulumArm")
            if pa:
                meshes = [pa]
        center_g, radius, vd = auto_frame_camera(meshes, view_dir_g=vdir, fill=fill, lens=46.0, aspect=1.0,
                                                 target_override_g=tgt)
        add_3pt_softboxes(center_g, radius=radius, cam_dir_g=vd)
        out_p = os.path.join(DIR_UI_ICONS, f"icon_trap_{key}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        print(f"[ICON] {os.path.relpath(out_p, g.REPO_ROOT)}")


def _pose_spring_icon(objs):
    fp = find_node(objs, "FlipperPlate")
    if fp:
        # In Blender Z-up imported from glTF Y-up: hinge along local X -> lift -Z (+Y in Blender) upward!
        fp.rotation_mode = 'XYZ'
        fp.rotation_euler.x = math.radians(28.0)


def _pose_boxing_icon(objs):
    sc = find_node(objs, "ScissorSpring")
    gl = find_node(objs, "GloveHead")
    if sc:
        sc.scale.z = 1.48
    if gl:
        gl.location.y -= 0.24  # Godot +Z = Blender -Y!


def _pose_turbine_icon(objs):
    fb = find_node(objs, "FanBlades")
    if fb:
        fb.rotation_mode = 'XYZ'
        fb.rotation_euler.y = math.radians(26.0)


def _pose_pendulum_icon(objs):
    pa = find_node(objs, "PendulumArm")
    if pa:
        pa.rotation_mode = 'XYZ'
        pa.rotation_euler.x = math.radians(20.0)


# ---------------------------------------------------------------------------
# 3. Four Sculpted Glossy 3D Award Trophy Icons (256x256 RGBA)
# ---------------------------------------------------------------------------
def _build_award_champion(m):
    mb = g.MeshBuilder("AwardChampion")
    # Chunky rounded navy stepped pedestal base + gold trim collar
    mb.cylinder(0.56, 0.22, m["navy_dark"], pos=(0.0, 0.11, 0.0), axis='Y', bevel=0.055, bevel_segs=3, segments=32)
    mb.torus(0.50, 0.042, m["crown_gold"], pos=(0.0, 0.22, 0.0), axis='Y', major_seg=32, minor_seg=12)
    mb.cylinder(0.42, 0.22, m["navy"], pos=(0.0, 0.30, 0.0), axis='Y', bevel=0.048, bevel_segs=3, segments=32)
    # Sculpted golden stem + collar ring
    mb.cylinder(0.18, 0.32, m["crown_gold"], r_bottom=0.22, pos=(0.0, 0.56, 0.0), axis='Y', bevel=0.032, segments=28)
    mb.torus(0.24, 0.052, m["brass"], pos=(0.0, 0.68, 0.0), axis='Y', major_seg=28, minor_seg=12)
    # Sculpted chalice trophy cup (smooth curved lathe revolution!)
    profile = [(0.16, 0.72), (0.34, 0.80), (0.50, 0.98), (0.56, 1.24),
               (0.58, 1.50), (0.62, 1.58), (0.54, 1.62), (0.48, 1.52),
               (0.43, 1.24), (0.30, 0.96), (0.04, 0.84)]
    sub = bmesh.new()
    segs = 36
    rings = []
    for r, y in profile:
        rings.append([sub.verts.new(g.g2b(math.cos(j / segs * 2 * math.pi) * r, y, math.sin(j / segs * 2 * math.pi) * r))
                      for j in range(segs)])
    for i in range(len(rings) - 1):
        for j in range(segs):
            j1 = (j + 1) % segs
            sub.faces.new((rings[i][j], rings[i][j1], rings[i + 1][j1], rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
    mb._merge_sub(sub, m["crown_gold"], smooth=True)
    # Bold rolled rim lip
    mb.torus(0.57, 0.058, m["sun_gold"], pos=(0.0, 1.56, 0.0), axis='Y', major_seg=36, minor_seg=14)
    # Sweeping chunky curved handles on left & right
    for side in (-1.0, 1.0):
        pts = [(side * 0.44, 0.94, 0.0), (side * 0.78, 0.96, 0.0),
               (side * 0.90, 1.24, 0.0), (side * 0.78, 1.48, 0.0), (side * 0.56, 1.48, 0.0)]
        mb.tube(pts, [0.068, 0.072, 0.072, 0.068, 0.064], m["crown_gold"], sides=18)
    # Raised glossy coral & gold 5-point star emblem on front (+Z)!
    make_star_prism(mb, m["coral"], outer_r=0.25, inner_r=0.11, points=5, depth=0.075,
                    pos=(0.0, 1.22, 0.54), rot_deg=(-8, 0, 0), bevel=0.020)
    # Two cute tiny golden sparkle pips near top
    make_star_prism(mb, m["white"], outer_r=0.12, inner_r=0.04, points=4, depth=0.04,
                    pos=(0.68, 1.72, 0.25), rot_deg=(0, 0, 14), bevel=0.01)
    make_star_prism(mb, m["sun_gold"], outer_r=0.10, inner_r=0.035, points=4, depth=0.035,
                    pos=(-0.72, 1.66, 0.25), rot_deg=(0, 0, -18), bevel=0.008)
    return [mb.build()]


def _build_award_top_trapper(m):
    mb = g.MeshBuilder("AwardTopTrapper")
    # Rounded cyan/navy snap-pad base angled playfully
    mb.rounded_box((1.05, 0.16, 1.05), m["navy"], pos=(0.0, 0.08, 0.0), bevel=0.05, segments=4)
    mb.rounded_box((0.92, 0.18, 0.92), m["cyan"], pos=(0.0, 0.12, 0.0), bevel=0.05, segments=4)
    mb.cylinder(0.36, 0.10, m["navy_dark"], pos=(0.0, 0.20, 0.0), axis='Y', bevel=0.025, segments=26)
    # Coiled gleaming golden helical spring surging upward-forward!
    pts = []
    for i in range(52):
        t = i / 51.0
        ang = t * 2.0 * math.pi * 4.0
        r = 0.26 + 0.04 * t
        pts.append((math.cos(ang) * r, 0.20 + t * 0.72, t * 0.18 + math.sin(ang) * r))
    mb.tube(pts, 0.056, m["crown_gold"], sides=14)
    # Glossy coral boxing glove launching dynamically off the spring top!
    gl_pos = Vector((0.0, 1.08, 0.24))
    mb.cylinder(0.28, 0.24, m["white"], r_bottom=0.22, pos=gl_pos + Vector((0, -0.14, -0.04)),
                rot_deg=(-22, 0, 0), axis='Y', bevel=0.055, bevel_segs=3, segments=28)
    mb.torus(0.26, 0.042, m["coral"], pos=gl_pos + Vector((0, -0.20, -0.06)),
             rot_deg=(-22, 0, 0), axis='Y', major_seg=26, minor_seg=12)
    mb.sphere(0.45, m["coral"], pos=gl_pos + Vector((0, 0.18, 0.10)),
              rot_deg=(-22, 0, 0), scale=(1.04, 1.06, 0.96), segments=32, rings=20)
    mb.sphere(0.36, m["coral"], pos=gl_pos + Vector((0, 0.36, 0.22)),
              rot_deg=(-22, 0, 0), scale=(1.10, 0.78, 0.88), segments=26, rings=16)
    mb.sphere(0.22, m["coral"], pos=gl_pos + Vector((0.38, 0.10, 0.16)),
              rot_deg=(-18, -14, 0), scale=(0.82, 1.24, 0.88), segments=22, rings=14)
    mb.rounded_box((0.24, 0.10, 0.12), m["white"], pos=gl_pos + Vector((0.0, -0.06, 0.26)),
                   rot_deg=(-22, 0, 0), bevel=0.035, segments=3)
    make_star_prism(mb, m["sun_gold"], outer_r=0.18, inner_r=0.065, points=4, depth=0.05,
                    pos=(0.56, 1.48, 0.42), rot_deg=(0, 0, 15), bevel=0.012)
    return [mb.build()]


def _build_award_combo_master(m):
    mb = g.MeshBuilder("AwardComboMaster")
    # Two interlocking chunky beveled toy gears (cyan + gold)!
    make_gear(mb, m["cyan"], m["navy_dark"], outer_r=0.60, inner_r=0.45, teeth=10, depth=0.26,
              pos=(-0.34, -0.14, 0.0), rot_deg=(0, 0, 12))
    make_gear(mb, m["sun_gold"], m["coral"], outer_r=0.46, inner_r=0.33, teeth=8, depth=0.26,
              pos=(0.44, 0.32, 0.08), rot_deg=(0, 0, 22))
    # Chrome hub studs
    mb.sphere(0.11, m["chrome"], pos=(-0.34, -0.14, 0.18), scale=(1.0, 1.0, 0.65), segments=18, rings=12)
    mb.sphere(0.095, m["chrome"], pos=(0.44, 0.32, 0.26), scale=(1.0, 1.0, 0.65), segments=18, rings=12)
    # Gleaming spark star bursting right between gears!
    make_star_prism(mb, m["white"], outer_r=0.30, inner_r=0.095, points=4, depth=0.09,
                    pos=(-0.22, 0.62, 0.20), rot_deg=(0, 0, 14), bevel=0.016)
    make_star_prism(mb, m["coral"], outer_r=0.16, inner_r=0.055, points=4, depth=0.06,
                    pos=(0.56, -0.34, 0.22), rot_deg=(0, 0, -16), bevel=0.012)
    return [mb.build()]


def _build_award_self_trap(m):
    mb = g.MeshBuilder("AwardSelfTrap")
    # Comical tilted bright-tangerine rounded toy hard-hat
    hat_rot = (14, -18, -16)
    rm = Euler([math.radians(a) for a in hat_rot], 'YXZ').to_matrix()

    def hp(x, y, z):
        return rm @ Vector((x, y, z))

    # Main dome shell
    mb.sphere(0.62, m["tangerine"], pos=hp(0.0, 0.02, 0.0), rot_deg=hat_rot,
              scale=(1.02, 0.86, 1.08), segments=34, rings=20)
    # Raised chunky center reinforcement crest rib
    mb.rounded_box((0.20, 0.56, 1.12), m["sun_gold"], pos=hp(0.0, 0.24, 0.0),
                   rot_deg=hat_rot, bevel=0.08, segments=4, bulge=0.16)
    # Curved navy sweatband trim collar
    mb.torus(0.60, 0.072, m["navy"], pos=hp(0.0, -0.02, 0.0), rot_deg=hat_rot,
             axis='Y', major_seg=34, minor_seg=12, scale=(1.04, 1.0, 1.10))
    # Wide front hard-hat visor brim
    mb.cylinder(0.72, 0.10, m["tangerine"], pos=hp(0.0, -0.05, 0.22), rot_deg=hat_rot,
                axis='Y', bevel=0.042, bevel_segs=3, segments=32)
    # Subtle tilted orbit swirl ring + 3 cute orbiting golden dizzy stars!
    orb_rot = (-12, 0, 16)
    orm = Euler([math.radians(a) for a in orb_rot], 'YXZ').to_matrix()
    orb_c = Vector((0.0, 0.72, 0.0))
    mb.torus(0.76, 0.024, m["white"], pos=orb_c, rot_deg=orb_rot,
             axis='Y', major_seg=40, minor_seg=10, arc_deg=290.0, cap_ends=True)
    for ang_deg, sc in ((25, 1.0), (145, 0.86), (265, 0.94)):
        a = math.radians(ang_deg)
        sp = orb_c + orm @ Vector((math.cos(a) * 0.78, 0.0, math.sin(a) * 0.78))
        make_star_prism(mb, m["sun_gold"], outer_r=0.22 * sc, inner_r=0.095 * sc, points=5,
                        depth=0.075, pos=sp, rot_deg=(0, ang_deg * 0.3, 18), bevel=0.016)
    return [mb.build()]


def render_award_icons():
    specs = [
        ("champion", _build_award_champion, (0.36, 0.30, 1.0), 0.82),
        ("top_trapper", _build_award_top_trapper, (0.68, 0.42, 1.0), 0.80),
        ("combo_master", _build_award_combo_master, (0.28, 0.22, 1.0), 0.82),
        ("self_trap", _build_award_self_trap, (0.24, 0.46, 1.0), 0.82),
    ]
    for key, build_fn, vdir, fill in specs:
        scene = setup_icon_studio(256, 256, samples=26, transparent=True, exposure=-0.10)
        m = g.init_materials()
        meshes = build_fn(m)
        center_g, radius, vd = auto_frame_camera(meshes, view_dir_g=vdir, fill=fill, lens=48.0, aspect=1.0)
        add_3pt_softboxes(center_g, radius=radius, cam_dir_g=vd)
        out_p = os.path.join(DIR_UI_ICONS, f"icon_award_{key}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        print(f"[ICON] {os.path.relpath(out_p, g.REPO_ROOT)}")


# ---------------------------------------------------------------------------
# 4. Six Glossy 3D Zodiac Portrait Icons (256x256 RGBA)
# ---------------------------------------------------------------------------
def render_zodiac_icons():
    specs = [
        ("dragon", "head_dragon.glb", "#28C794", (-0.52, 0.16, -1.0)),
        ("tiger", "head_tiger.glb", "#FF8A2B", (0.50, 0.15, -1.0)),
        ("rabbit", "head_rabbit.glb", "#FF85A1", (-0.48, 0.14, -1.0)),
        ("ox", "head_ox.glb", "#4DB6F5", (0.52, 0.16, -1.0)),
        ("rooster", "head_rooster.glb", "#FF4D4F", (-0.50, 0.18, -1.0)),
        ("pig", "head_pig.glb", "#B592F2", (0.48, 0.15, -1.0)),
    ]
    for key, head_glb, tint_hex, vdir in specs:
        scene = setup_icon_studio(256, 256, samples=24, transparent=True, exposure=-0.14)
        c_objs, _ = import_glb(os.path.join(g.DIR_CHARS, "zodiac_block_base.glb"))
        # Tint player vinyl body vividly!
        for o in c_objs:
            if o.type == 'MESH' and o.data:
                for ms in o.data.materials:
                    if ms and ms.name.startswith("Mat_PlayerTint"):
                        bsdf = ms.node_tree.nodes.get("Principled BSDF")
                        bsdf.inputs["Base Color"].default_value = g.hex_rgba(tint_hex)
        # Hide legs & lower belly for crisp heroic bust portrait (head + collar + shoulders peek!)
        for hide_name in ("LegL", "LegR", "BellyPanel", "ArmL", "ArmR"):
            hn = find_node(c_objs, hide_name)
            if hn:
                hn.hide_render = True
        h_objs, h_roots = import_glb(os.path.join(g.DIR_COSMETICS, head_glb))
        hs = find_node(c_objs, "HeadSlot")
        for hr in h_roots:
            hr.parent = hs
            hr.location = (0, 0, 0)
        head_meshes = [o for o in (c_objs + h_objs)
                       if o.type == 'MESH' and not o.hide_render and o.name not in ("Torso",)]
        # Slight upward-friendly bust framing keeping neck collar visible at bottom
        center_g, radius, vd = auto_frame_camera(head_meshes, view_dir_g=vdir, fill=0.80, lens=52.0, aspect=1.0)
        add_3pt_softboxes(center_g, radius=radius, cam_dir_g=vd)
        out_p = os.path.join(DIR_UI_ICONS, f"icon_zodiac_{key}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        print(f"[ICON] {os.path.relpath(out_p, g.REPO_ROOT)}")


def render_all_ui_assets():
    render_logo()
    render_trap_icons()
    render_award_icons()
    render_zodiac_icons()


# ---------------------------------------------------------------------------
# 5. V2 Verification Contact Sheets
# ---------------------------------------------------------------------------
def _add_studio_floor(y_godot=0.0, size=180.0, hex_col="#B9CFE0"):
    mat = g.make_mat("StudioFloorMat", hex_col, roughness=0.88)
    mesh = bpy.data.meshes.new("StudioFloor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    bm.to_mesh(mesh); bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new("StudioFloor", mesh)
    obj.location = g.g2b(0.0, y_godot - 0.002, 0.0)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _setup_daylight_tile_scene(res_x=420, res_y=340, samples=16):
    scene = setup_icon_studio(res_x, res_y, samples=samples, transparent=False, exposure=-0.30)
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = g.hex_rgba("#9DCBF0")
    bg.inputs["Strength"].default_value = 0.72
    sun_d = bpy.data.lights.new("SunKey", type='SUN')
    sun_d.energy = 2.15; sun_d.color = (1.0, 0.98, 0.94); sun_d.angle = math.radians(8.0)
    sun_o = bpy.data.objects.new("SunKey", sun_d)
    sun_o.rotation_euler = Euler((math.radians(46), math.radians(10), math.radians(-145)), 'XYZ')
    scene.collection.objects.link(sun_o)
    fill_d = bpy.data.lights.new("FillSun", type='SUN')
    fill_d.energy = 0.72; fill_d.color = (0.84, 0.92, 1.0); fill_d.angle = math.radians(22.0)
    fill_o = bpy.data.objects.new("FillSun", fill_d)
    fill_o.rotation_euler = Euler((math.radians(58), 0.0, math.radians(38)), 'XYZ')
    scene.collection.objects.link(fill_o)
    return scene


def _spawn_zodiac(head_glb=None, back_glb=None, tint_hex=None):
    c_objs, _ = import_glb(os.path.join(g.DIR_CHARS, "zodiac_block_base.glb"))
    if tint_hex:
        for o in c_objs:
            if o.type == 'MESH' and o.data:
                for ms in o.data.materials:
                    if ms and ms.name.startswith("Mat_PlayerTint"):
                        ms.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = g.hex_rgba(tint_hex)
    if head_glb:
        h_objs, h_roots = import_glb(os.path.join(g.DIR_COSMETICS, head_glb))
        hs = find_node(c_objs, "HeadSlot")
        for hr in h_roots:
            hr.parent = hs; hr.location = (0, 0, 0)
        c_objs.extend(h_objs)
    if back_glb:
        b_objs, b_roots = import_glb(os.path.join(g.DIR_COSMETICS, back_glb))
        bs = find_node(c_objs, "BackSlot")
        for br in b_roots:
            br.parent = bs; br.location = (0, 0, 0)
        c_objs.extend(b_objs)
    return c_objs


def render_v2_assets_sheet():
    tiles = []

    def rtile(name, label, setup_fn):
        scene = _setup_daylight_tile_scene(420, 340, samples=16)
        setup_fn()
        out_p = os.path.join(TMP_DIR, f"v2_{name}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        tiles.append((label, out_p))

    def cam_fit(objs, vdir, fill=0.80, lens=44.0):
        auto_frame_camera([o for o in objs if o.type == 'MESH'], view_dir_g=vdir, fill=fill, lens=lens, aspect=420/340)

    # Row 1: New & Hero Scenery + Podium + Pillowy Tile
    rtile("cloud", "bg_cloud (voxel remesh+smooth)",
          lambda: (_add_studio_floor(-1.8), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "bg_cloud.glb"))[0], (-0.6, 0.35, -1.0))))
    rtile("island", "bg_floating_island (+3 toy trees)",
          lambda: (_add_studio_floor(-3.2), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "bg_floating_island.glb"))[0], (-0.65, 0.38, -1.0))))
    rtile("balloon", "NEW bg_hot_air_balloon (7.2m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "bg_hot_air_balloon.glb"))[0], (-0.55, 0.16, 1.0), 0.78)))
    rtile("pinwheel", "NEW bg_pinwheel_tower (6.2m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "bg_pinwheel_tower.glb"))[0], (-0.42, 0.20, 1.0), 0.80)))
    rtile("podium", "NEW victory_podium_3d (1/2/3 +Z)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "victory_podium_3d.glb"))[0], (-0.36, 0.32, 1.0), 0.82)))
    rtile("tile", "tile_floor_2x2 (512 cushion+nrm)",
          lambda: (_add_studio_floor(-0.48), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "tile_floor_2x2.glb"))[0], (-0.62, 0.65, -0.78), 0.78)))

    # Row 2: Upgraded Seamless Characters + Bumper
    rtile("base_f", "zodiac_block_base (happy brows!)",
          lambda: (_add_studio_floor(0.0), cam_fit(_spawn_zodiac(), (-0.46, 0.24, -1.0), 0.80)))
    rtile("base_c", "CLOSE-UP (seamless cuffs/gloss)",
          lambda: (_add_studio_floor(0.0), auto_frame_camera([o for o in _spawn_zodiac(tint_hex="#FF8C5A") if o.type == 'MESH' and o.name not in ("LegL", "LegR")], view_dir_g=(0.42, 0.16, -1.0), fill=0.80, lens=50, aspect=420/340)))
    rtile("z_drag", "DRAGON (glossy AO vinyl)",
          lambda: (_add_studio_floor(0.0), cam_fit(_spawn_zodiac("head_dragon.glb", "back_dragon_wings.glb", "#28C794"), (-0.48, 0.22, -1.0), 0.80)))
    rtile("z_tig", "TIGER (front 3/4)",
          lambda: (_add_studio_floor(0.0), cam_fit(_spawn_zodiac("head_tiger.glb", "back_tiger_tail.glb", "#FF8A2B"), (0.48, 0.22, -1.0), 0.80)))
    rtile("z_rab", "RABBIT (front 3/4)",
          lambda: (_add_studio_floor(0.0), cam_fit(_spawn_zodiac("head_rabbit.glb", "back_rabbit_tail.glb", "#FF85A1"), (-0.46, 0.20, -1.0), 0.80)))
    rtile("bumper", "obs_bumper_pillar (plush rings)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "obs_bumper_pillar.glb"))[0], (-0.6, 0.44, -1.0), 0.80)))

    # Row 3: Upgraded Obstacles & Arches
    rtile("sweep", "obs_sweeper_bar (6.4m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "obs_sweeper_bar.glb"))[0], (-0.55, 0.46, -1.0), 0.82)))
    rtile("push", "obs_pusher_gate (3.8m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "obs_pusher_gate.glb"))[0], (-0.58, 0.36, -1.0), 0.80)))
    rtile("seesaw", "obs_seesaw_plank (7.5m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "obs_seesaw_plank.glb"))[0], (-0.75, 0.32, -0.92), 0.82)))
    rtile("finish", "finish_crown_arch (royal vinyl)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "finish_crown_arch.glb"))[0], (-0.45, 0.22, -1.0), 0.84)))
    rtile("chk", "checkpoint_arch (10m)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "checkpoint_arch.glb"))[0], (-0.45, 0.24, -1.0), 0.84)))
    rtile("rail", "rail_guard_2m (plush bars)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_COURSE, "rail_guard_2m.glb"))[0], (-0.56, 0.34, -1.0), 0.80)))

    # Row 4: All 6 Upgraded Vinyl Traps
    rtile("t_spr", "trap_spring_flipper",
          lambda: (_add_studio_floor(0.0), _pose_spring_icon(o := import_glb(os.path.join(g.DIR_TRAPS, "trap_spring_flipper.glb"))[0]), cam_fit(o, (-0.72, 0.65, -0.95), 0.80)))
    rtile("t_ice", "trap_ice_slip (crystal bevels)",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_TRAPS, "trap_ice_slip.glb"))[0], (-0.68, 0.72, -0.95), 0.80)))
    rtile("t_trb", "trap_turbo_boost",
          lambda: (_add_studio_floor(0.0), cam_fit(import_glb(os.path.join(g.DIR_TRAPS, "trap_turbo_boost.glb"))[0], (-0.68, 0.72, -0.95), 0.80)))
    rtile("t_box", "trap_boxing_wall (+Z)",
          lambda: (_add_studio_floor(-1.3), _pose_boxing_icon(o := import_glb(os.path.join(g.DIR_TRAPS, "trap_boxing_wall.glb"))[0]), cam_fit(o, (-0.78, 0.32, 1.0), 0.80)))
    rtile("t_wnd", "trap_wind_turbine (+Z)",
          lambda: (_add_studio_floor(-1.3), _pose_turbine_icon(o := import_glb(os.path.join(g.DIR_TRAPS, "trap_wind_turbine.glb"))[0]), cam_fit(o, (-0.76, 0.32, 1.0), 0.80)))
    rtile("t_pnd", "trap_pendulum_mallet",
          lambda: (_add_studio_floor(-4.0), cam_fit(import_glb(os.path.join(g.DIR_TRAPS, "trap_pendulum_mallet.glb"))[0], (-0.72, 0.25, -1.0), 0.82)))

    manifest = {
        "output": os.path.join(g.DIR_OUT_SHEETS, "v2_assets_sheet.png"),
        "title": "Trap Toy Dash V2  |  Soft-Vinyl Sculpts + Cycles Vertex AO (COLOR_0) + New Scenery & Podium",
        "rows": [tiles[0:6], tiles[6:12], tiles[12:18], tiles[18:24]],
    }
    mpath = os.path.join(TMP_DIR, "v2_assets_manifest.json")
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    stitch_code = f"""
import json, os
from PIL import Image, ImageDraw, ImageFont

with open({mpath!r}, 'r', encoding='utf-8') as f:
    sh = json.load(f)
fp = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
f_title = ImageFont.truetype(fp, 28) if os.path.exists(fp) else ImageFont.load_default()
f_label = ImageFont.truetype(fp, 14) if os.path.exists(fp) else ImageFont.load_default()

rows = sh['rows']
pad = 14; header_h = 62; label_h = 28
cell_w, cell_h = 420, 340
cols = max(len(r) for r in rows)
canvas_w = cols * cell_w + pad * (cols + 1)
canvas_h = header_h + len(rows) * (cell_h + label_h) + pad * (len(rows) + 1)
canvas = Image.new('RGB', (canvas_w, canvas_h), (235, 244, 251))
draw = ImageDraw.Draw(canvas)
draw.rectangle([0, 0, canvas_w, header_h], fill=(24, 43, 73))
draw.text((pad, 15), sh['title'], fill=(255, 212, 59), font=f_title)

y = header_h + pad
for r in rows:
    x = pad
    for label, p in r:
        im = Image.open(p).convert('RGB').resize((cell_w, cell_h), Image.Resampling.LANCZOS)
        draw.rounded_rectangle([x - 2, y - 2, x + cell_w + 2, y + cell_h + label_h + 2], radius=8,
                               fill=(255, 255, 255), outline=(184, 202, 216), width=2)
        canvas.paste(im, (x, y))
        draw.rectangle([x, y + cell_h, x + cell_w, y + cell_h + label_h], fill=(244, 241, 232))
        draw.text((x + 8, y + cell_h + 6), label, fill=(24, 43, 73), font=f_label)
        x += cell_w + pad
    y += cell_h + label_h + pad

canvas.save(sh['output'], 'PNG')
print('[SHEET SAVED]', sh['output'], canvas.size)
"""
    subprocess.run(["python3", "-c", stitch_code], check=True)


def stitch_ui_icons_sheet():
    """Composite logo + all 16 transparent 3D PNG icons over a subtle checkerboard + check alpha!"""
    items = {
        "logo": os.path.join(DIR_UI, "logo_trap_toy_dash.png"),
        "rows": [
            ("6 Glossy 3D Trap Icons (256x256 RGBA)", [
                ("spring_flipper", os.path.join(DIR_UI_ICONS, "icon_trap_spring_flipper.png")),
                ("ice_slip", os.path.join(DIR_UI_ICONS, "icon_trap_ice_slip.png")),
                ("turbo_boost", os.path.join(DIR_UI_ICONS, "icon_trap_turbo_boost.png")),
                ("boxing_wall", os.path.join(DIR_UI_ICONS, "icon_trap_boxing_wall.png")),
                ("wind_turbine", os.path.join(DIR_UI_ICONS, "icon_trap_wind_turbine.png")),
                ("pendulum_mallet", os.path.join(DIR_UI_ICONS, "icon_trap_pendulum_mallet.png")),
            ]),
            ("4 Sculpted 3D Award Trophy Icons (256x256 RGBA)", [
                ("champion", os.path.join(DIR_UI_ICONS, "icon_award_champion.png")),
                ("top_trapper", os.path.join(DIR_UI_ICONS, "icon_award_top_trapper.png")),
                ("combo_master", os.path.join(DIR_UI_ICONS, "icon_award_combo_master.png")),
                ("self_trap", os.path.join(DIR_UI_ICONS, "icon_award_self_trap.png")),
            ]),
            ("6 Glossy 3D Zodiac Portrait Icons (256x256 RGBA)", [
                ("dragon", os.path.join(DIR_UI_ICONS, "icon_zodiac_dragon.png")),
                ("tiger", os.path.join(DIR_UI_ICONS, "icon_zodiac_tiger.png")),
                ("rabbit", os.path.join(DIR_UI_ICONS, "icon_zodiac_rabbit.png")),
                ("ox", os.path.join(DIR_UI_ICONS, "icon_zodiac_ox.png")),
                ("rooster", os.path.join(DIR_UI_ICONS, "icon_zodiac_rooster.png")),
                ("pig", os.path.join(DIR_UI_ICONS, "icon_zodiac_pig.png")),
            ]),
        ],
        "output": os.path.join(g.DIR_OUT_SHEETS, "v2_ui_icons_sheet.png"),
    }
    mpath = os.path.join(TMP_DIR, "v2_ui_manifest.json")
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(items, f, indent=2)

    stitch_code = f"""
import json, os
from PIL import Image, ImageDraw, ImageFont

with open({mpath!r}, 'r', encoding='utf-8') as f:
    data = json.load(f)

fp = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
f_title = ImageFont.truetype(fp, 28) if os.path.exists(fp) else ImageFont.load_default()
f_sec = ImageFont.truetype(fp, 20) if os.path.exists(fp) else ImageFont.load_default()
f_lbl = ImageFont.truetype(fp, 14) if os.path.exists(fp) else ImageFont.load_default()

def make_checker(w, h, tile=16):
    im = Image.new('RGBA', (w, h), (255, 255, 255, 255))
    d = ImageDraw.Draw(im)
    for yy in range(0, h, tile):
        for xx in range(0, w, tile):
            if ((xx // tile) + (yy // tile)) % 2 == 1:
                d.rectangle([xx, yy, xx + tile - 1, yy + tile - 1], fill=(220, 230, 240, 255))
    return im

def check_alpha(im, name):
    assert im.mode == 'RGBA', f"{{name}} not RGBA: {{im.mode}}"
    a = im.split()[3]
    mn, mx = a.getextrema()
    c_alphas = [a.getpixel((0, 0)), a.getpixel((im.width-1, 0)), a.getpixel((0, im.height-1)), a.getpixel((im.width-1, im.height-1))]
    print(f"  ALPHA OK {{name:22s}} | size={{im.size}} | min/max={{mn}}..{{mx}} | corners={{c_alphas}}")
    assert mn == 0 and mx >= 250, f"Bad alpha range in {{name}}: {{mn}}..{{mx}}"
    assert all(c == 0 for c in c_alphas), f"Non-transparent corner in {{name}}: {{c_alphas}}"
    return f"a:{{mn}}-{{mx}}"

pad = 20; cell_sz = 236; label_h = 30; sec_h = 36
canvas_w = 6 * cell_sz + 7 * pad
logo_box_h = 380
canvas_h = 68 + logo_box_h + 3 * (sec_h + cell_sz + label_h + pad) + 2 * pad
canvas = Image.new('RGBA', (canvas_w, canvas_h), (235, 244, 251, 255))
draw = ImageDraw.Draw(canvas)
draw.rectangle([0, 0, canvas_w, 64], fill=(24, 43, 73, 255))
draw.text((pad, 16), "Trap Toy Dash V2  |  Sculpted 3D Logo + 16 Transparent Cycles 3D UI Icons (Zero Emojis!)",
          fill=(255, 212, 59, 255), font=f_title)

# Logo banner over checkerboard
logo_im = Image.open(data['logo']).convert('RGBA')
l_stat = check_alpha(logo_im, 'logo_trap_toy_dash')
lw, lh = canvas_w - 2 * pad, logo_box_h - 32
chk_logo = make_checker(lw, lh, tile=20)
lr = logo_im.resize((int(lh * logo_im.width / logo_im.height), lh), Image.Resampling.LANCZOS)
chk_logo.alpha_composite(lr, ((lw - lr.width) // 2, 0))
canvas.alpha_composite(chk_logo, (pad, 78))
draw.rectangle([pad, 78, pad + lw, 78 + lh], outline=(184, 202, 216, 255), width=2)
draw.text((pad + 10, 78 + lh + 4), f"logo_trap_toy_dash.png (1024x512 RGBA, {{l_stat}})", fill=(24, 43, 73, 255), font=f_lbl)

y = 78 + logo_box_h
for sec_title, items in data['rows']:
    draw.text((pad, y + 6), sec_title, fill=(24, 43, 73, 255), font=f_sec)
    y += sec_h
    x = pad
    for name, p in items:
        im = Image.open(p).convert('RGBA')
        stat = check_alpha(im, name)
        chk = make_checker(cell_sz, cell_sz, tile=16)
        imr = im.resize((cell_sz, cell_sz), Image.Resampling.LANCZOS)
        chk.alpha_composite(imr, (0, 0))
        canvas.alpha_composite(chk, (x, y))
        draw.rectangle([x, y, x + cell_sz, y + cell_sz + label_h], outline=(184, 202, 216, 255), width=2)
        draw.rectangle([x + 1, y + cell_sz, x + cell_sz - 1, y + cell_sz + label_h - 1], fill=(244, 241, 232, 255))
        draw.text((x + 8, y + cell_sz + 7), f"{{name}}  [{{stat}}]", fill=(24, 43, 73, 255), font=f_lbl)
        x += cell_sz + pad
    y += cell_sz + label_h + pad

canvas.convert('RGB').save(data['output'], 'PNG')
print('[UI SHEET SAVED]', data['output'], canvas.size)
"""
    subprocess.run(["python3", "-c", stitch_code], check=True)


if __name__ == "__main__":
    render_all_ui_assets()
    render_v2_assets_sheet()
    stitch_ui_icons_sheet()
