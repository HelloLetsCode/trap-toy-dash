"""
generate_trap_toy_assets.py
Procedural Blender 4.0.2 asset generator for 《機關玩具跑 / Trap Toy Dash》.

Generates 32 commercial-quality daylight vinyl-toy .glb assets:
  - 1 character base (assets/models/characters/zodiac_block_base.glb)
  - 6 zodiac headgear (assets/models/characters/cosmetics/head_*.glb)
  - 7 back/tail accessories (assets/models/characters/cosmetics/back_*.glb)
  - 12 modular course pieces (assets/models/course/*.glb)
  - 6 surface-snap traps (assets/models/traps/trap_*.glb)

Also verifies all 32 exported GLBs (glTF v2 header, >2KB size, node hierarchy,
bounds) and renders two daylight Cycles CPU contact sheets stitched via PIL:
  - tools/blender/chars_zodiac_sheet.png
  - tools/blender/course_traps_sheet.png

Run:
  /usr/bin/blender --background --python /home/antigravity/trap-toy-dash/tools/blender/generate_trap_toy_assets.py
"""

import json
import math
import os
import struct
import subprocess
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = "/home/antigravity/trap-toy-dash"
DIR_CHARS = os.path.join(REPO_ROOT, "assets/models/characters")
DIR_COSMETICS = os.path.join(REPO_ROOT, "assets/models/characters/cosmetics")
DIR_COURSE = os.path.join(REPO_ROOT, "assets/models/course")
DIR_TRAPS = os.path.join(REPO_ROOT, "assets/models/traps")
DIR_OUT_SHEETS = os.path.join(REPO_ROOT, "tools/blender")
TMP_RENDER_DIR = os.path.join(DIR_OUT_SHEETS, "_tmp_renders")

for d in (DIR_CHARS, DIR_COSMETICS, DIR_COURSE, DIR_TRAPS, TMP_RENDER_DIR):
    os.makedirs(d, exist_ok=True)


# ---------------------------------------------------------------------------
# Coordinate conversion helpers: Godot Y-up <-> Blender Z-up
# Proper rotation (+90 deg around X): det = +1 (preserves face winding)
#   Godot +X -> Blender +X
#   Godot +Y -> Blender +Z
#   Godot -Z (Forward) -> Blender +Y
#   Godot +Z (Back)    -> Blender -Y
# ---------------------------------------------------------------------------
def g2b(x, y, z):
    return Vector((x, -z, y))


def b2g(x, y, z):
    return Vector((x, z, -y))


G2B_MAT3 = Matrix((
    (1.0, 0.0, 0.0),
    (0.0, 0.0, -1.0),
    (0.0, 1.0, 0.0),
))
G2B_MAT4 = G2B_MAT3.to_4x4()


def g_mat(pos=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
    """Build a Blender 4x4 transform matrix from Godot-space pos/euler/scale."""
    rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
    scl = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    trans_g = Matrix.Translation(Vector(pos))
    return G2B_MAT4 @ (trans_g @ rot_g @ scl) @ G2B_MAT4.inverted()


# ---------------------------------------------------------------------------
# Color & Material Library (Blender 4.0.2 safe Principled BSDF sockets only)
# ---------------------------------------------------------------------------
def srgb_ch_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(hex_str, alpha=1.0):
    h = hex_str.lstrip("#")
    r = srgb_ch_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_ch_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_ch_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def make_mat(name, hex_color, roughness=0.4, metallic=0.0, alpha=1.0,
             coat=0.0, coat_rough=0.1, emission_hex=None, emission_strength=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = hex_rgba(hex_color, alpha)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Alpha"].default_value = alpha
    if coat > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = coat_rough
    if emission_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_rgba(emission_hex, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    mat.diffuse_color = hex_rgba(hex_color, alpha)
    return mat


def init_materials():
    m = {}
    # Track & Architecture (Daylight 4-layer palette)
    m["ivory"] = make_mat("Mat_TrackIvory", "#F7F5EE", roughness=0.72)
    m["sky_slate"] = make_mat("Mat_SkySlate", "#E4EDF2", roughness=0.66)
    m["groove"] = make_mat("Mat_GrooveSlate", "#C3D2DD", roughness=0.80)
    m["navy"] = make_mat("Mat_SafetyNavy", "#3A4E6C", roughness=0.36, coat=0.22, coat_rough=0.18)
    m["navy_dark"] = make_mat("Mat_NavyDark", "#25344B", roughness=0.30, coat=0.25, coat_rough=0.15)
    m["white"] = make_mat("Mat_ToyWhite", "#FFFFFF", roughness=0.36, coat=0.25, coat_rough=0.14)
    m["cream"] = make_mat("Mat_SoftCream", "#FFF6E5", roughness=0.40, coat=0.18, coat_rough=0.22)
    m["socket_cyan"] = make_mat("Mat_SocketCyanGray", "#CFE8F2", roughness=0.50, coat=0.15)

    # Signal Obstacles & Traps
    m["coral"] = make_mat("Mat_CoralRed", "#FF4D4F", roughness=0.24, coat=0.50, coat_rough=0.10)
    m["coral_pad"] = make_mat("Mat_CoralPad", "#FF5C5E", roughness=0.34, coat=0.30, coat_rough=0.18)
    m["tangerine"] = make_mat("Mat_KineticTangerine", "#FF922B", roughness=0.26, coat=0.44, coat_rough=0.12)
    m["cyan"] = make_mat("Mat_ElectricCyan", "#12B8D6", roughness=0.26, coat=0.42, coat_rough=0.12)
    m["cyan_glow"] = make_mat("Mat_CyanGlow", "#3CE0F8", roughness=0.20, coat=0.40,
                              emission_hex="#18CBE8", emission_strength=0.9)
    m["ice"] = make_mat("Mat_IceSky", "#4DABF7", roughness=0.12, coat=0.80, coat_rough=0.05)
    m["ice_deep"] = make_mat("Mat_IceDeep", "#2F8FE6", roughness=0.18, coat=0.70, coat_rough=0.08)
    m["ice_frost"] = make_mat("Mat_IceFrost", "#EBF6FF", roughness=0.30, coat=0.35, coat_rough=0.15)
    m["sun_gold"] = make_mat("Mat_SunshineGold", "#FFD43B", roughness=0.26, metallic=0.12,
                             coat=0.45, coat_rough=0.10)
    m["crown_gold"] = make_mat("Mat_CrownGold", "#FFD43B", roughness=0.20, metallic=0.82,
                               coat=0.35, coat_rough=0.08)
    m["brass"] = make_mat("Mat_AntiqueBrass", "#F0B429", roughness=0.22, metallic=0.88,
                          coat=0.25, coat_rough=0.12)
    m["chrome"] = make_mat("Mat_ChromeSilver", "#DCE4EC", roughness=0.20, metallic=0.92,
                           coat=0.20, coat_rough=0.08)
    m["steel"] = make_mat("Mat_SteelGray", "#8FA0B5", roughness=0.34, metallic=0.68)
    m["dark_pit"] = make_mat("Mat_DarkPit", "#2C3B50", roughness=0.60, metallic=0.15)

    # Backdrop Props
    m["cloud"] = make_mat("Mat_CloudWhite", "#FFFFFF", roughness=0.82)
    m["mint_bg"] = make_mat("Mat_PastelMint", "#C9E2D8", roughness=0.72)
    m["sky_bg"] = make_mat("Mat_SoftSky", "#B7D5EA", roughness=0.76)
    m["sky_bg_dark"] = make_mat("Mat_SoftSkyDeep", "#97BED9", roughness=0.78)

    # Character Base (Mat_PlayerTint kept distinct for clean per-player recoloring in Godot!)
    m["player_tint"] = make_mat("Mat_PlayerTint", "#4AC3DF", roughness=0.28, coat=0.42, coat_rough=0.12)
    m["player_seam"] = make_mat("Mat_PlayerSeam", "#2D8FA8", roughness=0.45, coat=0.15)
    m["eye_dark"] = make_mat("Mat_EyeDark", "#182B49", roughness=0.05, coat=1.0, coat_rough=0.02)
    m["eye_shine"] = make_mat("Mat_EyeShine", "#FFFFFF", roughness=0.08,
                              emission_hex="#FFFFFF", emission_strength=0.65)
    m["blush"] = make_mat("Mat_CheekBlush", "#FF9AA8", roughness=0.58)
    m["sneaker_accent"] = make_mat("Mat_SneakerAccent", "#FF6B6B", roughness=0.30, coat=0.35)

    # Zodiac Cosmetics
    m["dragon_mint"] = make_mat("Mat_DragonMint", "#28C794", roughness=0.28, coat=0.40, coat_rough=0.12)
    m["dragon_dark"] = make_mat("Mat_DragonDeep", "#18946D", roughness=0.32, coat=0.30)
    m["tiger_orange"] = make_mat("Mat_TigerOrange", "#FF8A2B", roughness=0.30, coat=0.36, coat_rough=0.14)
    m["tiger_stripe"] = make_mat("Mat_TigerNavy", "#22324A", roughness=0.38, coat=0.15)
    m["rabbit_pink"] = make_mat("Mat_RabbitPink", "#FF85A1", roughness=0.34, coat=0.32, coat_rough=0.15)
    m["rabbit_inner"] = make_mat("Mat_RabbitCream", "#FFEFE6", roughness=0.50, coat=0.10)
    m["ox_blue"] = make_mat("Mat_OxSkyBlue", "#4DB6F5", roughness=0.30, coat=0.36, coat_rough=0.14)
    m["ox_horn"] = make_mat("Mat_OxIvoryHorn", "#FFF4E0", roughness=0.26, coat=0.45, coat_rough=0.10)
    m["rooster_red"] = make_mat("Mat_RoosterCoral", "#FF4D4F", roughness=0.28, coat=0.42, coat_rough=0.12)
    m["rooster_gold"] = make_mat("Mat_RoosterGold", "#FFC93C", roughness=0.30, coat=0.38, coat_rough=0.12)
    m["pig_lavender"] = make_mat("Mat_PigLavender", "#B592F2", roughness=0.32, coat=0.36, coat_rough=0.14)
    m["pig_pink"] = make_mat("Mat_PigBlush", "#F7B7D6", roughness=0.42, coat=0.20)
    return m


# ---------------------------------------------------------------------------
# Scene Reset & Object / Mesh Utilities
# ---------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return init_materials()


def get_mat_index(mesh_data, mat):
    for i, existing in enumerate(mesh_data.materials):
        if existing == mat:
            return i
    mesh_data.materials.append(mat)
    return len(mesh_data.materials) - 1


def apply_box_uv(bm, scale=1.0):
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def new_bm():
    return bmesh.new()


def tag_faces(faces, mat_idx, smooth=True):
    for f in faces:
        f.material_index = mat_idx
        f.smooth = smooth


class MeshBuilder:
    """Multi-material bmesh builder working directly in Godot Y-up coordinates!"""

    def __init__(self, name, uv_scale=0.65):
        self.name = name
        self.uv_scale = uv_scale
        self.bm = bmesh.new()
        self.mats = []
        self.mat_map = {}

    def mat_idx(self, mat):
        if mat.name not in self.mat_map:
            self.mat_map[mat.name] = len(self.mats)
            self.mats.append(mat)
        return self.mat_map[mat.name]

    def _finish_part(self, verts, mat, xform_b, smooth=True):
        m_idx = self.mat_idx(mat)
        vset = set(verts)
        faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
        bmesh.ops.transform(self.bm, matrix=xform_b, verts=verts)
        tag_faces(faces, m_idx, smooth=smooth)
        return verts, faces

    def rounded_box(self, size, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
                    bevel=0.05, segments=3, bulge=0.0, smooth=True,
                    profile=0.5, scale=(1, 1, 1), clamp_overlap=True):
        """Box sized (gx, gy, gz) in Godot space, rounded via bmesh bevel."""
        sx, sy, sz = size[0], size[1], size[2]
        # Build in Blender space directly sized (sx, sz, sy) via g_mat -> actually build in Godot space & transform!
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0)
        bmesh.ops.scale(sub, vec=(sx, sy, sz), verts=sub.verts)
        if bevel > 0.0:
            max_bev = min(sx, sy, sz) * 0.49
            eff_bev = min(bevel, max_bev)
            bmesh.ops.bevel(
                sub,
                geom=list(sub.edges),
                offset=eff_bev,
                segments=segments,
                profile=profile,
                affect='EDGES',
                clamp_overlap=clamp_overlap,
            )
        if bulge != 0.0:
            # Gentle vinyl-toy pillow curvature around center
            hx, hy, hz = max(sx * 0.5, 1e-4), max(sy * 0.5, 1e-4), max(sz * 0.5, 1e-4)
            for v in sub.verts:
                nx, ny, nz = v.co.x / hx, v.co.y / hy, v.co.z / hz
                r = math.sqrt(nx * nx + ny * ny + nz * nz)
                if r > 1e-5:
                    target_x = (nx / r) * hx
                    target_y = (ny / r) * hy
                    target_z = (nz / r) * hz
                    v.co.x = v.co.x * (1.0 - bulge) + target_x * bulge
                    v.co.y = v.co.y * (1.0 - bulge) + target_y * bulge
                    v.co.z = v.co.z * (1.0 - bulge) + target_z * bulge
        # Transform from Godot local -> Godot pos/rot/scale -> Blender
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        scl_g = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ scl_g
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def sphere(self, radius, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
               scale=(1, 1, 1), segments=20, rings=14, smooth=True):
        sub = bmesh.new()
        bmesh.ops.create_uvsphere(sub, u_segments=segments, v_segments=rings, radius=radius)
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        scl_g = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ scl_g
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def cylinder(self, radius, depth, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
                 r_bottom=None, segments=24, bevel=0.0, bevel_segs=2,
                 axis='Y', cap_ends=True, smooth=True):
        """Cylinder aligned along Godot axis 'X', 'Y', or 'Z', centered at pos."""
        r1 = radius if r_bottom is None else r_bottom
        r2 = radius
        sub = bmesh.new()
        bmesh.ops.create_cone(
            sub, cap_ends=cap_ends, cap_tris=False, segments=segments,
            radius1=r1, radius2=r2, depth=depth
        )
        # create_cone is along local Z. Map local Z -> requested Godot axis:
        if axis == 'Y':
            ax_mat = Euler((math.radians(-90.0), 0.0, 0.0), 'XYZ').to_matrix().to_4x4()
        elif axis == 'X':
            ax_mat = Euler((0.0, math.radians(90.0), 0.0), 'XYZ').to_matrix().to_4x4()
        else:
            ax_mat = Matrix.Identity(4)

        if bevel > 0.0 and cap_ends:
            cap_edges = [
                e for e in sub.edges
                if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4
                and abs(abs(e.verts[0].co.z) - depth * 0.5) < 1e-3
            ]
            if cap_edges:
                eff_bev = min(bevel, depth * 0.45, max(min(r1, r2), 0.005) * 0.45)
                bmesh.ops.bevel(
                    sub, geom=cap_edges, offset=eff_bev, segments=bevel_segs,
                    profile=0.5, affect='EDGES', clamp_overlap=True
                )
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ ax_mat
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def torus(self, major_r, minor_r, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
              major_seg=28, minor_seg=14, axis='Y', arc_deg=360.0,
              cap_ends=False, scale=(1, 1, 1), smooth=True):
        """Torus or partial arc centered at pos lying perpendicular to Godot axis."""
        sub = bmesh.new()
        full = abs(arc_deg - 360.0) < 1e-3
        steps = major_seg if full else major_seg + 1
        rings = []
        for i in range(steps):
            t = (i / major_seg) * math.radians(arc_deg)
            ct, st = math.cos(t), math.sin(t)
            ring = []
            for j in range(minor_seg):
                p = (j / minor_seg) * 2.0 * math.pi
                cp, sp = math.cos(p), math.sin(p)
                rr = major_r + minor_r * cp
                x = rr * ct
                y = rr * st
                z = minor_r * sp
                ring.append(sub.verts.new((x, y, z)))
            rings.append(ring)

        num_links = major_seg if full else major_seg
        for i in range(num_links):
            r0 = rings[i]
            r1 = rings[(i + 1) % len(rings)]
            for j in range(minor_seg):
                j1 = (j + 1) % minor_seg
                sub.faces.new((r0[j], r1[j], r1[j1], r0[j1]))

        if not full and cap_ends:
            sub.faces.new(list(reversed(rings[0])))
            sub.faces.new(rings[-1])

        if axis == 'Y':
            ax_mat = Euler((math.radians(-90.0), 0.0, 0.0), 'XYZ').to_matrix().to_4x4()
        elif axis == 'X':
            ax_mat = Euler((0.0, math.radians(90.0), 0.0), 'XYZ').to_matrix().to_4x4()
        else:
            ax_mat = Matrix.Identity(4)

        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        scl_g = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ scl_g @ ax_mat
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def tube(self, points_g, radii, mat, sides=14, cap_start=True, cap_end=True,
             scale_profile=(1.0, 1.0), smooth=True):
        """Swept tapered circular/elliptical tube along Godot-space 3D polyline."""
        pts = [Vector(p) for p in points_g]
        if isinstance(radii, (int, float)):
            rads = [float(radii)] * len(pts)
        else:
            rads = [float(r) for r in radii]
        sub = bmesh.new()
        rings = []
        prev_up = Vector((0, 1, 0))
        for i, p in enumerate(pts):
            if i == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif i == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                t1 = (pts[i] - pts[i - 1]).normalized()
                t2 = (pts[i + 1] - pts[i]).normalized()
                tangent = (t1 + t2)
                tangent = tangent.normalized() if tangent.length > 1e-5 else t2
            if abs(tangent.dot(prev_up)) > 0.96:
                prev_up = Vector((1, 0, 0)) if abs(tangent.x) < 0.8 else Vector((0, 0, 1))
            right = tangent.cross(prev_up).normalized()
            up = right.cross(tangent).normalized()
            prev_up = up
            r = rads[i]
            ring = []
            for j in range(sides):
                ang = (j / sides) * 2.0 * math.pi
                ca, sa = math.cos(ang), math.sin(ang)
                pos_g = p + right * (ca * r * scale_profile[0]) + up * (sa * r * scale_profile[1])
                ring.append(sub.verts.new(g2b(pos_g.x, pos_g.y, pos_g.z)))
            rings.append(ring)

        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for j in range(sides):
                j1 = (j + 1) % sides
                sub.faces.new((r0[j], r0[j1], r1[j1], r1[j]))
        if cap_start:
            # Smooth rounded cap tip
            c = g2b(*pts[0])
            t0 = g2b(*(pts[1] - pts[0]).normalized())
            tip = sub.verts.new(c - t0 * rads[0] * 0.45)
            for j in range(sides):
                j1 = (j + 1) % sides
                sub.faces.new((rings[0][j1], rings[0][j], tip))
        if cap_end:
            c = g2b(*pts[-1])
            t1 = g2b(*(pts[-1] - pts[-2]).normalized())
            tip = sub.verts.new(c + t1 * rads[-1] * 0.45)
            for j in range(sides):
                j1 = (j + 1) % sides
                sub.faces.new((rings[-1][j], rings[-1][j1], tip))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def polygon_prism(self, pts_2d_xz, height, mat, y_base=0.0, pos=(0, 0, 0),
                      rot_deg=(0, 0, 0), bevel=0.02, bevel_segs=2, smooth=True):
        """Extrude a 2D (x, z) polygon upward along Godot +Y with optional bevel."""
        sub = bmesh.new()
        bottom_verts = [sub.verts.new((x, y_base, z)) for (x, z) in pts_2d_xz]
        top_verts = [sub.verts.new((x, y_base + height, z)) for (x, z) in pts_2d_xz]
        n = len(pts_2d_xz)
        sub.faces.new(bottom_verts)
        sub.faces.new(list(reversed(top_verts)))
        for i in range(n):
            i1 = (i + 1) % n
            sub.faces.new((bottom_verts[i], bottom_verts[i1], top_verts[i1], top_verts[i]))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(
                sub, geom=list(sub.edges), offset=bevel, segments=bevel_segs,
                profile=0.5, affect='EDGES', clamp_overlap=True
            )
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def chevron_xz(self, width, depth, thickness, height, mat, pos=(0, 0, 0),
                   dir_sign=-1.0, bevel=0.010):
        """Watertight shared-vertex two-quad chevron in Godot XZ plane (ZERO coplanar overlap!)."""
        hw = width * 0.5
        hd = depth * 0.5
        cx, cy, cz = pos
        # Leading edge (apex toward dir_sign * Z) and trailing edge (offset opposite dir_sign)
        tip_lead = dir_sign * hd
        wing_lead = -dir_sign * (hd - thickness)
        tip_trail = dir_sign * (hd - thickness)
        wing_trail = -dir_sign * hd
        # 8 perimeter vertices in XZ (top & bottom rings), split cleanly into TWO convex quads
        # Left wing quad + Right wing quad share exact center vertices -> ZERO self-overlap!
        sub = bmesh.new()
        def mk_pair(x, z):
            vb = sub.verts.new((cx + x, cy, cz + z))
            vt = sub.verts.new((cx + x, cy + height, cz + z))
            return vb, vt

        # Order: left-back-outer, center-lead, right-back-outer, right-back-inner, center-trail, left-back-inner
        l_lead = mk_pair(-hw, wing_lead)
        c_lead = mk_pair(0.0, tip_lead)
        r_lead = mk_pair(hw, wing_lead)
        r_trail = mk_pair(hw, wing_trail)
        c_trail = mk_pair(0.0, tip_trail)
        l_trail = mk_pair(-hw, wing_trail)

        # Two clean convex top & bottom quads (zero concave n-gon!)
        sub.faces.new((l_lead[1], c_lead[1], c_trail[1], l_trail[1]))
        sub.faces.new((c_lead[1], r_lead[1], r_trail[1], c_trail[1]))
        sub.faces.new((l_trail[0], c_trail[0], c_lead[0], l_lead[0]))
        sub.faces.new((c_trail[0], r_trail[0], r_lead[0], c_lead[0]))
        # Perimeter side walls
        ring = [l_lead, c_lead, r_lead, r_trail, c_trail, l_trail]
        for i in range(len(ring)):
            a = ring[i]
            b = ring[(i + 1) % len(ring)]
            sub.faces.new((a[0], b[0], b[1], a[1]))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            eff_bev = min(bevel, height * 0.28, thickness * 0.22)
            sharp_edges = [e for e in sub.edges if len(e.link_faces) == 2 and e.calc_face_angle() > 0.1]
            if sharp_edges:
                bmesh.ops.bevel(
                    sub, geom=sharp_edges, offset=eff_bev, segments=2,
                    profile=0.5, affect='EDGES', clamp_overlap=True
                )
        bmesh.ops.transform(sub, matrix=G2B_MAT4, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        # Flat shading preserves razor-crisp planar top surface highlights!
        self._merge_sub(sub, mat, smooth=False)

    def _merge_sub(self, sub, mat, smooth=True):
        m_idx = self.mat_idx(mat)
        vert_map = {}
        for v in sub.verts:
            vert_map[v] = self.bm.verts.new(v.co)
        for f in sub.faces:
            try:
                nf = self.bm.faces.new([vert_map[v] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = smooth
            except ValueError:
                pass
        sub.free()

    def build(self, parent=None, local_pos_g=(0, 0, 0)):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        apply_box_uv(self.bm, scale=self.uv_scale)
        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat in self.mats:
            mesh.materials.append(mat)
        mesh.update()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        if parent is not None:
            obj.parent = parent
        obj.location = g2b(*local_pos_g)
        return obj


def make_empty(name, parent=None, local_pos_g=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.12
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    obj.location = g2b(*local_pos_g)
    return obj


def select_hierarchy(root):
    bpy.ops.object.select_all(action='DESELECT')
    stack = [root]
    while stack:
        o = stack.pop()
        o.select_set(True)
        stack.extend(list(o.children))
    bpy.context.view_layer.objects.active = root


def export_glb(root, filepath):
    select_hierarchy(root)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    print(f"[EXPORT] {os.path.relpath(filepath, REPO_ROOT)} ({os.path.getsize(filepath)} bytes)")


# ---------------------------------------------------------------------------
# Helper: Reusable cute sneaker & arm mittens for character base
# ---------------------------------------------------------------------------
def build_sneaker(mb, m, side=1.0, toe_out_deg=8.0):
    """Chunky rounded toy sneaker resting strictly at Godot Y = 0.0, facing -Z!"""
    rot_y = -side * toe_out_deg
    # Navy rubber tread base (Y = 0.0 .. 0.025)
    mb.rounded_box((0.17, 0.028, 0.255), m["navy_dark"], pos=(0.0, 0.014, -0.042),
                   rot_deg=(0, rot_y, 0), bevel=0.012, segments=2)
    # Chunky white midsole (Y = 0.02 .. 0.068)
    mb.rounded_box((0.178, 0.050, 0.268), m["white"], pos=(0.0, 0.043, -0.042),
                   rot_deg=(0, rot_y, 0), bevel=0.020, segments=3)
    # Soft upper dome body (Y = 0.05 .. 0.145)
    mb.rounded_box((0.156, 0.095, 0.220), m["white"], pos=(0.0, 0.095, -0.032),
                   rot_deg=(0, rot_y, 0), bevel=0.040, segments=3, bulge=0.14)
    # Coral rounded toe bumper puff
    mb.sphere(0.072, m["sneaker_accent"], pos=(side * 0.016, 0.088, -0.105),
              rot_deg=(0, rot_y, 0), scale=(1.04, 0.72, 0.90), segments=18, rings=12)
    # Heel tab accent
    mb.rounded_box((0.090, 0.060, 0.042), m["navy"], pos=(-side * 0.009, 0.108, 0.072),
                   rot_deg=(0, rot_y, 0), bevel=0.016, segments=2)
    # Two cute lace bars across instep
    for i, dz in enumerate((-0.050, -0.022)):
        mb.rounded_box((0.090, 0.018, 0.018), m["navy"],
                       pos=(side * (0.007 - i * 0.002), 0.140 - i * 0.004, dz),
                       rot_deg=(12, rot_y, 0), bevel=0.007, segments=2)
    # Ankle cuff collar ring
    mb.cylinder(0.078, 0.048, m["white"], pos=(0.0, 0.145, 0.010),
                bevel=0.014, bevel_segs=2, axis='Y', segments=20)
    mb.cylinder(0.072, 0.020, m["navy"], pos=(0.0, 0.168, 0.010),
                bevel=0.006, bevel_segs=2, axis='Y', segments=20)


# ---------------------------------------------------------------------------
# A. Character Base: zodiac_block_base.glb
# ---------------------------------------------------------------------------
def build_zodiac_block_base(m):
    root = make_empty("ZodiacBlockBase")

    # Torso (soft-beveled rounded-cube vinyl body, Y = 0.23 .. 0.62)
    t_mb = MeshBuilder("Torso")
    t_mb.rounded_box((0.50, 0.40, 0.40), m["player_tint"], pos=(0.0, 0.425, 0.0),
                     bevel=0.105, segments=4, bulge=0.12)
    # Hip shorts band slight skirt flair (grounding silhouette!)
    t_mb.rounded_box((0.525, 0.125, 0.425), m["player_tint"], pos=(0.0, 0.285, 0.0),
                     bevel=0.050, segments=3, bulge=0.08)
    # Subtle flush waist parting ring (no side wings poking out!)
    t_mb.rounded_box((0.492, 0.016, 0.392), m["player_seam"], pos=(0.0, 0.335, 0.0),
                     bevel=0.008, segments=2)
    # Neck joint collar ring
    t_mb.cylinder(0.118, 0.055, m["navy"], pos=(0.0, 0.620, 0.0),
                  bevel=0.014, bevel_segs=2, axis='Y', segments=24)
    # Subtle tiny back socket ring for BackSlot at (0, 0.45, +0.20)
    t_mb.torus(0.056, 0.012, m["cream"], pos=(0.0, 0.45, 0.194), axis='Z',
               major_seg=20, minor_seg=10)
    t_mb.cylinder(0.048, 0.016, m["player_seam"], pos=(0.0, 0.45, 0.191), axis='Z',
                  bevel=0.004, segments=16)
    torso = t_mb.build(parent=root)

    # BellyPanel (separate node, cream cushion patch on -Z front)
    bp_mb = MeshBuilder("BellyPanel")
    bp_mb.rounded_box((0.30, 0.24, 0.055), m["cream"], pos=(0.0, 0.405, -0.192),
                      bevel=0.026, segments=3, bulge=0.14)
    bp_mb.build(parent=torso)

    # BackSlot empty at upper-back center facing +Z
    make_empty("BackSlot", parent=root, local_pos_g=(0.0, 0.45, 0.205))

    # Legs (pivoted at hips, soles strictly at Godot Y = 0.0!)
    for side_name, sx in (("LegL", -0.145), ("LegR", 0.145)):
        side = -1.0 if sx < 0 else 1.0
        leg_mb = MeshBuilder(side_name)
        # Short chunky thigh-shin cylinder from hip (local Y=0) down to sneaker cuff (local Y=-0.085)
        leg_mb.cylinder(0.082, 0.13, m["player_tint"], r_bottom=0.072,
                        pos=(0.0, -0.045, 0.008), bevel=0.024, bevel_segs=2,
                        axis='Y', segments=20)
        # Translate sneaker into Leg local space where world Y=0 -> local Y=-0.25!
        sn_mb = MeshBuilder(side_name + "_tmp")
        build_sneaker(sn_mb, m, side=side, toe_out_deg=8.0)
        bmesh.ops.transform(sn_mb.bm, matrix=Matrix.Translation(g2b(0.0, -0.25, 0.0)),
                            verts=sn_mb.bm.verts)
        # Merge sneaker into leg_mb cleanly
        for mat in sn_mb.mats:
            leg_mb.mat_idx(mat)
        mat_remap = [leg_mb.mat_idx(mat) for mat in sn_mb.mats]
        vmap = {v: leg_mb.bm.verts.new(v.co) for v in sn_mb.bm.verts}
        for f in sn_mb.bm.faces:
            try:
                nf = leg_mb.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = mat_remap[f.material_index]
                nf.smooth = f.smooth
            except ValueError:
                pass
        sn_mb.bm.free()
        leg_mb.build(parent=root, local_pos_g=(sx, 0.25, 0.0))

    # Arms (pivoted at shoulders, chunky short arms ending in PLUMP SPHERICAL MITTENS — ZERO C-CLAWS!)
    for side_name, sx in (("ArmL", -0.275), ("ArmR", 0.275)):
        side = -1.0 if sx < 0 else 1.0
        arm_mb = MeshBuilder(side_name)
        # Shoulder puff ball
        arm_mb.sphere(0.095, m["player_tint"], pos=(0.0, -0.015, 0.0),
                      scale=(1.05, 0.96, 1.02), segments=18, rings=12)
        # Short chunky arm tube angled out slightly (~24 deg)
        arm_mb.tube(
            [(0.0, -0.02, 0.0), (side * 0.045, -0.105, -0.006), (side * 0.072, -0.175, -0.018)],
            [0.080, 0.076, 0.070],
            m["player_tint"], sides=18
        )
        # Rounded cream wrist cuff ring
        arm_mb.cylinder(0.075, 0.036, m["cream"],
                        pos=(side * 0.076, -0.185, -0.020),
                        rot_deg=(6, 0, -side * 18), bevel=0.012, bevel_segs=2,
                        axis='Y', segments=20)
        # Plump spherical mitten hand (ZERO claws, ZERO notch!)
        arm_mb.sphere(0.090, m["cream"],
                      pos=(side * 0.096, -0.245, -0.030),
                      scale=(0.98, 1.04, 0.96), segments=22, rings=16)
        # Soft tiny rounded thumb bump facing inward-forward
        arm_mb.sphere(0.042, m["cream"],
                      pos=(side * 0.036, -0.238, -0.078),
                      scale=(0.88, 1.05, 0.95), segments=16, rings=12)
        arm_mb.build(parent=root, local_pos_g=(sx, 0.545, 0.0))

    # HeadPivot at neck (0, 0.62, 0)
    head_pivot = make_empty("HeadPivot", parent=root, local_pos_g=(0.0, 0.62, 0.0))

    # HeadBlock (HUGE adorable rounded-cube vinyl head — NO top stud, NO cylinder!)
    hb_mb = MeshBuilder("HeadBlock")
    hb_mb.rounded_box((0.72, 0.61, 0.62), m["player_tint"], pos=(0.0, 0.325, 0.0),
                      bevel=0.145, segments=4, bulge=0.14)
    # Subtle soft flush rounded side vinyl joint caps (follows cube contour cleanly, zero tabs!)
    for side in (-1.0, 1.0):
        hb_mb.sphere(0.056, m["player_seam"], pos=(side * 0.342, 0.310, 0.02),
                     scale=(0.35, 1.0, 1.0), segments=16, rings=10)
    hb_mb.build(parent=head_pivot)

    # FacePlate (slightly proud rounded-square cream face plate facing Godot -Z!)
    fp_mb = MeshBuilder("FacePlate")
    fp_mb.rounded_box((0.545, 0.405, 0.055), m["cream"], pos=(0.0, 0.295, -0.305),
                      bevel=0.080, segments=4, bulge=0.06)
    # Cute tiny rounded mouth smirk on FacePlate (kept gentle & joyful!)
    fp_mb.torus(0.040, 0.009, m["eye_dark"], pos=(0.0, 0.215, -0.332),
                rot_deg=(0, 0, -148), axis='Z', arc_deg=116, major_seg=14, minor_seg=8,
                cap_ends=True)
    # Cute tiny soft eyebrows
    for sx, rot_z in ((-0.135, 10), (0.135, -10)):
        fp_mb.rounded_box((0.066, 0.018, 0.014), m["navy"], pos=(sx, 0.408, -0.331),
                          rot_deg=(0, 0, rot_z), bevel=0.007, segments=2)
    fp_mb.build(parent=head_pivot)

    # EyeL & EyeR (glossy dark #182B49 rounded eyes + crisp white catchlight dots facing -Z)
    for ename, sx in (("EyeL", -0.135), ("EyeR", 0.135)):
        e_mb = MeshBuilder(ename)
        e_mb.rounded_box((0.095, 0.116, 0.048), m["eye_dark"], pos=(0.0, 0.0, 0.0),
                         bevel=0.042, segments=4, bulge=0.16)
        # Main upper-right catchlight dot
        e_mb.sphere(0.022, m["eye_shine"], pos=(0.019, 0.024, -0.024),
                    scale=(0.95, 1.05, 0.48), segments=14, rings=10)
        # Secondary tiny lower-left catchlight dot
        e_mb.sphere(0.010, m["eye_shine"], pos=(-0.017, -0.022, -0.024),
                    scale=(1.0, 1.0, 0.45), segments=10, rings=8)
        e_mb.build(parent=head_pivot, local_pos_g=(sx, 0.312, -0.328))

    # CheekL & CheekR (soft blush dots)
    for cname, sx in (("CheekL", -0.195), ("CheekR", 0.195)):
        c_mb = MeshBuilder(cname)
        c_mb.sphere(0.042, m["blush"], pos=(0.0, 0.0, 0.0),
                    scale=(1.22, 0.72, 0.35), segments=16, rings=10)
        c_mb.build(parent=head_pivot, local_pos_g=(sx, 0.236, -0.330))

    # HeadSlot at exact top-center of HeadBlock (local Y = 0.62 -> world Y = 1.24)
    make_empty("HeadSlot", parent=head_pivot, local_pos_g=(0.0, 0.62, 0.0))

    export_glb(root, os.path.join(DIR_CHARS, "zodiac_block_base.glb"))


# ---------------------------------------------------------------------------
# B. 6 Zodiac Snap-On Headgear (origin (0,0,0) at HeadSlot, facing Godot -Z)
# ---------------------------------------------------------------------------
def build_head_dragon(m):
    root = make_empty("HeadDragon")
    mb = MeshBuilder("DragonHeadgear")
    # Emerald-mint dragon hood crest cap hugging HeadBlock crown
    mb.rounded_box((0.68, 0.16, 0.56), m["dragon_mint"], pos=(0.0, -0.045, 0.03),
                   bevel=0.075, segments=4, bulge=0.10)
    # Brow ridge trim hugging front top edge (-Z)
    mb.rounded_box((0.62, 0.078, 0.115), m["dragon_dark"], pos=(0.0, -0.088, -0.225),
                   rot_deg=(12, 0, 0), bevel=0.036, segments=3)
    # Three rounded dorsal ridge spikes along center crown curving back (+Z)
    spike_specs = [
        (0.0, 0.065, -0.08, 0.095, 0.12),
        (0.0, 0.080, 0.08, 0.110, 0.14),
        (0.0, 0.020, 0.235, 0.090, 0.12),
    ]
    for sx, sy, sz, rad, h in spike_specs:
        mb.sphere(rad, m["crown_gold"], pos=(sx, sy, sz), rot_deg=(-22, 0, 0),
                  scale=(0.48, h / rad, 1.05), segments=18, rings=12)
        mb.sphere(rad * 0.72, m["dragon_dark"], pos=(sx, sy - 0.045, sz + 0.015),
                  scale=(0.65, 0.60, 0.90), segments=14, rings=10)
    # Twin curved gleaming gold horns sweeping up & back
    for side in (-1.0, 1.0):
        pts = [
            (side * 0.20, 0.01, -0.06),
            (side * 0.25, 0.13, 0.01),
            (side * 0.30, 0.25, 0.10),
            (side * 0.28, 0.35, 0.19),
            (side * 0.24, 0.40, 0.26),
        ]
        rads = [0.072, 0.062, 0.048, 0.033, 0.018]
        mb.tube(pts, rads, m["crown_gold"], sides=16)
        # Horn base collar ring
        mb.torus(0.074, 0.018, m["dragon_dark"], pos=(side * 0.20, 0.02, -0.055),
                 rot_deg=(-18, 0, side * 18), axis='Y', major_seg=18, minor_seg=10)
        # Cute side cheek fins hugging head sides
        for fi, (fy, fz, fsc) in enumerate(((-0.22, -0.06, 1.0), (-0.31, 0.02, 0.78))):
            mb.sphere(0.088 * fsc, m["dragon_mint"],
                      pos=(side * 0.385, fy, fz),
                      rot_deg=(18, -side * 24, -side * 15),
                      scale=(0.36, 0.72, 1.45), segments=16, rings=12)
            mb.sphere(0.052 * fsc, m["crown_gold"],
                      pos=(side * 0.405, fy, fz + 0.05),
                      rot_deg=(18, -side * 24, -side * 15),
                      scale=(0.32, 0.55, 1.15), segments=14, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_dragon.glb"))


def build_head_tiger(m):
    root = make_empty("HeadTiger")
    mb = MeshBuilder("TigerHeadgear")
    # Rounded tangerine forehead/top tiger cap hugging HeadBlock
    mb.rounded_box((0.68, 0.165, 0.56), m["tiger_orange"], pos=(0.0, -0.042, 0.01),
                   bevel=0.078, segments=4, bulge=0.10)
    # Bold navy forehead stripe cap ("王" motif) on front (-Z)
    for sy in (-0.015, -0.065, -0.115):
        w = 0.23 if abs(sy + 0.065) > 0.02 else 0.18
        mb.rounded_box((w, 0.024, 0.055), m["tiger_stripe"], pos=(0.0, sy, -0.255),
                       rot_deg=(18, 0, 0), bevel=0.010, segments=2)
    mb.rounded_box((0.032, 0.125, 0.052), m["tiger_stripe"], pos=(0.0, -0.065, -0.252),
                   rot_deg=(18, 0, 0), bevel=0.010, segments=2)
    # Side cheek stripes hugging upper corners
    for side in (-1.0, 1.0):
        for sy, sz in ((-0.035, -0.12), (-0.095, -0.08)):
            mb.rounded_box((0.065, 0.024, 0.13), m["tiger_stripe"],
                           pos=(side * 0.328, sy, sz), rot_deg=(0, side * 12, 0),
                           bevel=0.008, segments=2)
        # Cute plump rounded tiger ears
        mb.sphere(0.118, m["tiger_orange"], pos=(side * 0.265, 0.10, -0.02),
                  rot_deg=(-6, 0, -side * 16), scale=(1.02, 1.04, 0.54), segments=22, rings=14)
        mb.sphere(0.072, m["cream"], pos=(side * 0.265, 0.098, -0.062),
                  rot_deg=(-6, 0, -side * 16), scale=(0.95, 0.98, 0.38), segments=18, rings=12)
        mb.rounded_box((0.095, 0.026, 0.036), m["tiger_stripe"],
                       pos=(side * 0.268, 0.175, -0.028), rot_deg=(-6, 0, -side * 16),
                       bevel=0.010, segments=2)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_tiger.glb"))


def build_head_rabbit(m):
    root = make_empty("HeadRabbit")
    mb = MeshBuilder("RabbitHeadgear")
    # Soft strawberry-pink rounded headband crown trim
    mb.rounded_box((0.68, 0.12, 0.52), m["rabbit_pink"], pos=(0.0, -0.032, 0.0),
                   bevel=0.056, segments=4, bulge=0.08)
    # Tall rounded-block bunny ears (left slightly straight, right playfully tilted!)
    ear_specs = [(-0.195, 0.255, 0.0, -6.0, -5.0, 0.43), (0.205, 0.245, 0.02, -16.0, 12.0, 0.41)]
    for ex, ey, ez, rx, rz, eh in ear_specs:
        mb.rounded_box((0.175, eh, 0.105), m["rabbit_pink"], pos=(ex, ey, ez),
                       rot_deg=(rx, 0, rz), bevel=0.048, segments=4, bulge=0.14)
        # Soft cream inner ear pad facing -Z forward
        rot_m = Euler((math.radians(rx), 0.0, math.radians(rz)), 'YXZ').to_matrix()
        offset = rot_m @ Vector((0.0, -0.015, -0.045))
        mb.rounded_box((0.108, eh * 0.72, 0.042), m["rabbit_inner"],
                       pos=(ex + offset.x, ey + offset.y, ez + offset.z),
                       rot_deg=(rx, 0, rz), bevel=0.020, segments=3, bulge=0.10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_rabbit.glb"))


def build_head_ox(m):
    root = make_empty("HeadOx")
    mb = MeshBuilder("OxHeadgear")
    # Sky-blue rounded crown cap
    mb.rounded_box((0.69, 0.155, 0.55), m["ox_blue"], pos=(0.0, -0.040, 0.01),
                   bevel=0.072, segments=4, bulge=0.09)
    # Cute tuft puff on top center
    mb.sphere(0.088, m["tiger_stripe"], pos=(0.0, 0.055, -0.07),
              scale=(1.25, 0.72, 1.05), segments=18, rings=12)
    for side in (-1.0, 1.0):
        # Chunky curved ivory horns sweeping wide & upward
        pts = [
            (side * 0.25, 0.0, -0.04),
            (side * 0.36, 0.06, -0.06),
            (side * 0.44, 0.17, -0.08),
            (side * 0.42, 0.29, -0.07),
            (side * 0.35, 0.37, -0.05),
        ]
        rads = [0.076, 0.068, 0.056, 0.040, 0.022]
        mb.tube(pts, rads, m["ox_horn"], sides=18)
        # Gold collar band near horn base
        mb.torus(0.076, 0.018, m["crown_gold"], pos=(side * 0.265, 0.01, -0.042),
                 rot_deg=(0, 0, -side * 72), axis='Y', major_seg=20, minor_seg=10)
        # Cute rounded sky-blue side ears jutting out under horns
        mb.sphere(0.095, m["ox_blue"], pos=(side * 0.395, -0.14, 0.01),
                  rot_deg=(0, -side * 10, side * 18), scale=(1.25, 0.65, 0.72),
                  segments=18, rings=12)
        mb.sphere(0.058, m["cream"], pos=(side * 0.40, -0.145, -0.032),
                  rot_deg=(0, -side * 10, side * 18), scale=(1.15, 0.52, 0.35),
                  segments=14, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_ox.glb"))


def build_head_rooster(m):
    root = make_empty("HeadRooster")
    mb = MeshBuilder("RoosterHeadgear")
    # Cheerful golden cap collar hugging top of HeadBlock
    mb.rounded_box((0.64, 0.11, 0.50), m["rooster_gold"], pos=(0.0, -0.030, 0.0),
                   bevel=0.052, segments=4, bulge=0.08)
    # Vivid coral-red rounded triple-lobe rooster comb crest arching front (-Z) to back (+Z)
    lobes = [
        (-0.155, 0.165, 0.105, 0.125, -20),
        (0.010, 0.235, 0.118, 0.165, -2),
        (0.175, 0.155, 0.098, 0.120, 24),
    ]
    for lz, ly, rad, h, rx in lobes:
        mb.sphere(rad, m["rooster_red"], pos=(0.0, ly, lz), rot_deg=(rx, 0, 0),
                  scale=(0.62, h / rad, 1.08), segments=22, rings=14)
    # Connecting comb base strip
    mb.rounded_box((0.115, 0.135, 0.44), m["rooster_red"], pos=(0.0, 0.08, 0.01),
                   bevel=0.050, segments=3)
    # Side cute golden feather tufts
    for side in (-1.0, 1.0):
        mb.sphere(0.068, m["rooster_gold"], pos=(side * 0.34, -0.06, -0.02),
                  rot_deg=(0, 0, -side * 25), scale=(0.65, 1.0, 1.1), segments=14, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_rooster.glb"))


def build_head_pig(m):
    root = make_empty("HeadPig")
    mb = MeshBuilder("PigHeadgear")
    # Lavender soft rounded cap
    mb.rounded_box((0.68, 0.145, 0.54), m["pig_lavender"], pos=(0.0, -0.036, 0.005),
                   bevel=0.068, segments=4, bulge=0.09)
    # Playful curled tuft cap on top center
    pts = [
        (0.0, 0.03, 0.02),
        (0.02, 0.09, -0.03),
        (0.0, 0.15, -0.07),
        (-0.04, 0.17, -0.02),
        (-0.02, 0.125, 0.025),
    ]
    mb.tube(pts, [0.048, 0.042, 0.036, 0.028, 0.020], m["pig_pink"], sides=14)
    # Cute folded triangular-rounded ears flaring outward & drooping slightly forward (-Z)
    for side in (-1.0, 1.0):
        mb.rounded_box((0.220, 0.205, 0.082), m["pig_lavender"],
                       pos=(side * 0.340, 0.045, -0.075),
                       rot_deg=(28, -side * 16, -side * 46),
                       bevel=0.038, segments=3, bulge=0.18)
        mb.rounded_box((0.140, 0.128, 0.042), m["pig_pink"],
                       pos=(side * 0.335, 0.022, -0.112),
                       rot_deg=(28, -side * 16, -side * 46),
                       bevel=0.020, segments=3, bulge=0.12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_pig.glb"))


# ---------------------------------------------------------------------------
# C. 7 Back / Tail Accessories (origin (0,0,0) at BackSlot, protruding +Z!)
# ---------------------------------------------------------------------------
def build_back_dragon_wings(m):
    root = make_empty("BackDragonWings")
    mb = MeshBuilder("DragonWings")
    # Mount hub disc sitting flush at Z = 0
    mb.cylinder(0.085, 0.055, m["dragon_dark"], pos=(0.0, 0.0, 0.022),
                axis='Z', bevel=0.018, segments=20)
    for side in (-1.0, 1.0):
        # Gold leading bone curve arching outward & upward (+Z backward)
        bone_pts = [
            (side * 0.04, 0.02, 0.04),
            (side * 0.18, 0.14, 0.10),
            (side * 0.34, 0.24, 0.15),
            (side * 0.44, 0.20, 0.18),
        ]
        mb.tube(bone_pts, [0.046, 0.040, 0.034, 0.024], m["crown_gold"], sides=14)
        # Cute stubby rounded mint wing lobes (3 scalloped feathers fused cleanly)
        lobe_specs = [
            (side * 0.21, 0.08, 0.12, 0.14, 0.13, -18),
            (side * 0.31, 0.10, 0.15, 0.12, 0.14, -30),
            (side * 0.17, -0.02, 0.10, 0.11, 0.09, -6),
        ]
        for lx, ly, lz, rw, rh, rz in lobe_specs:
            mb.sphere(1.0, m["dragon_mint"], pos=(lx, ly, lz),
                      rot_deg=(12, -side * 18, side * rz),
                      scale=(rw, rh, 0.044), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_dragon_wings.glb"))


def build_back_tiger_tail(m):
    root = make_empty("BackTigerTail")
    mb = MeshBuilder("TigerTail")
    pts = [
        (0.0, 0.0, 0.0),
        (0.0, -0.04, 0.10),
        (0.0, -0.05, 0.21),
        (0.0, 0.02, 0.31),
        (0.0, 0.12, 0.39),
        (0.0, 0.20, 0.42),
    ]
    rads = [0.056, 0.054, 0.052, 0.048, 0.044, 0.040]
    mb.tube(pts, rads, m["tiger_orange"], sides=16)
    # 4 crisp navy stripe rings along tail
    for idx, ring_r in ((1, 0.056), (2, 0.055), (3, 0.050), (4, 0.046)):
        p = Vector(pts[idx])
        d = (Vector(pts[idx + 1]) - Vector(pts[idx - 1])).normalized()
        pitch = math.degrees(math.atan2(-d.y, d.z))
        mb.cylinder(ring_r * 1.04, 0.032, m["tiger_stripe"], pos=p,
                    rot_deg=(pitch, 0, 0), axis='Z', bevel=0.008, segments=16)
    # Dark tip cap
    mb.sphere(0.045, m["tiger_stripe"], pos=pts[-1], segments=16, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_tiger_tail.glb"))


def build_back_rabbit_tail(m):
    root = make_empty("BackRabbitTail")
    mb = MeshBuilder("RabbitTail")
    # Fluffy clustered rounded cream bunny puff tail protruding +Z
    puffs = [
        (0.0, 0.0, 0.125, 0.125),
        (-0.070, 0.040, 0.115, 0.078),
        (0.070, 0.040, 0.115, 0.078),
        (-0.068, -0.048, 0.110, 0.076),
        (0.068, -0.048, 0.110, 0.076),
        (0.0, 0.075, 0.105, 0.074),
        (0.0, -0.062, 0.152, 0.072),
        (0.0, 0.015, 0.215, 0.082),
    ]
    for px, py, pz, pr in puffs:
        mb.sphere(pr, m["cream"], pos=(px, py, pz), segments=18, rings=12)
    # Base mount ring tucked cleanly inside
    mb.cylinder(0.060, 0.040, m["rabbit_pink"], pos=(0.0, 0.0, 0.02),
                axis='Z', bevel=0.012, segments=18)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_rabbit_tail.glb"))


def build_back_ox_tail(m):
    root = make_empty("BackOxTail")
    mb = MeshBuilder("OxTail")
    pts = [
        (0.0, 0.0, 0.0),
        (0.0, -0.03, 0.10),
        (0.0, -0.09, 0.21),
        (0.0, -0.14, 0.30),
        (0.0, -0.12, 0.38),
    ]
    rads = [0.044, 0.038, 0.034, 0.032, 0.030]
    mb.tube(pts, rads, m["ox_blue"], sides=16)
    # Gold band above brush tuft
    mb.torus(0.036, 0.012, m["crown_gold"], pos=(0.0, -0.125, 0.365),
             rot_deg=(-12, 0, 0), axis='Z', major_seg=16, minor_seg=8)
    # Teardrop navy tuft at end
    mb.sphere(0.068, m["tiger_stripe"], pos=(0.0, -0.11, 0.435),
              rot_deg=(12, 0, 0), scale=(0.86, 0.86, 1.38), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_ox_tail.glb"))


def build_back_rooster_wings(m):
    root = make_empty("BackRoosterWings")
    mb = MeshBuilder("RoosterWings")
    mb.cylinder(0.075, 0.050, m["rooster_red"], pos=(0.0, 0.0, 0.022),
                axis='Z', bevel=0.016, segments=18)
    for side in (-1.0, 1.0):
        # Folded golden-yellow rounded wing feathers + coral tip plumes
        feathers = [
            (side * 0.16, 0.05, 0.095, 0.135, 0.088, 12, m["rooster_gold"]),
            (side * 0.24, 0.00, 0.135, 0.130, 0.078, -6, m["rooster_gold"]),
            (side * 0.28, -0.05, 0.175, 0.118, 0.066, -24, m["rooster_red"]),
        ]
        for fx, fy, fz, rw, rh, rz, fmat in feathers:
            mb.sphere(1.0, fmat, pos=(fx, fy, fz),
                      rot_deg=(14, -side * 22, side * rz),
                      scale=(rw, rh, 0.048), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_rooster_wings.glb"))


def build_back_pig_tail(m):
    root = make_empty("BackPigTail")
    mb = MeshBuilder("PigTail")
    # Playful curled lavender spiral tail protruding along +Z
    pts = []
    steps = 36
    for i in range(steps):
        t = i / (steps - 1)
        ang = t * 2.0 * math.pi * 1.45
        r = 0.072 * (1.0 - 0.35 * t)
        x = math.sin(ang) * r
        y = math.cos(ang) * r - r * 0.25 + 0.03 * t
        z = 0.02 + t * 0.22
        pts.append((x, y, z))
    rads = [0.036 * (1.0 - 0.38 * (i / (steps - 1))) for i in range(steps)]
    mb.tube(pts, rads, m["pig_lavender"], sides=14)
    # Cute rounded tip knob
    mb.sphere(0.028, m["pig_pink"], pos=pts[-1], segments=14, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_pig_tail.glb"))


def build_back_windup_key(m):
    """Oversized antique-gold/brass wind-up key strictly symmetric around Godot Z axis!"""
    root = make_empty("BackWindupKey")
    mb = MeshBuilder("WindupKey")
    # Mounting washer collar at Z = 0.02
    mb.cylinder(0.078, 0.036, m["brass"], pos=(0.0, 0.0, 0.018),
                axis='Z', bevel=0.012, segments=24)
    # Cylindrical shaft centered precisely on X=0, Y=0 from Z=0.0 to Z=0.19
    mb.cylinder(0.038, 0.20, m["brass"], pos=(0.0, 0.0, 0.10),
                axis='Z', bevel=0.008, segments=20)
    # Center knuckle joint boss
    mb.sphere(0.056, m["crown_gold"], pos=(0.0, 0.0, 0.205),
              scale=(0.85, 1.05, 0.90), segments=20, rings=14)
    # Symmetric twin-loop bow handle in the X-Y plane (facing rear chase camera, spinning smoothly around Z!)
    for sy in (-1.0, 1.0):
        mb.torus(0.115, 0.036, m["crown_gold"], pos=(0.0, sy * 0.132, 0.215),
                 rot_deg=(0, 0, 0), axis='Z', major_seg=28, minor_seg=14,
                 scale=(1.14, 1.02, 1.0))
        # Inner antique-brass decorative fillet ring
        mb.torus(0.092, 0.015, m["brass"], pos=(0.0, sy * 0.132, 0.215),
                 axis='Z', major_seg=24, minor_seg=10, scale=(1.14, 1.02, 1.0))
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_windup_key.glb"))


# ---------------------------------------------------------------------------
# D. Course 1 Modular Architecture (12 assets)
# ---------------------------------------------------------------------------
def build_tile_floor_2x2(m):
    """2.0m x 0.45m x 2.0m, TOP SURFACE STRICTLY at Godot Y = 0.0."""
    root = make_empty("TileFloor2x2")
    mb = MeshBuilder("TileFloor", uv_scale=0.5)
    # Main pale sky-slate underside shell (Y = -0.45 .. -0.09)
    mb.rounded_box((1.96, 0.36, 1.96), m["sky_slate"], pos=(0.0, -0.27, 0.0),
                   bevel=0.045, segments=3)
    # Subtle groove recessed rim collar (Y = -0.10 .. -0.032)
    mb.rounded_box((1.995, 0.068, 1.995), m["groove"], pos=(0.0, -0.066, 0.0),
                   bevel=0.018, segments=2)
    # Matte ivory beveled top plate STRICTLY ending at Y = 0.0 (height 0.072 -> center -0.036)
    mb.rounded_box((1.92, 0.072, 1.92), m["ivory"], pos=(0.0, -0.036, 0.0),
                   bevel=0.022, segments=3)
    # Corner recessed subtle locator dimples (toy snap-grid feel without cluttering traps)
    for cx in (-0.82, 0.82):
        for cz in (-0.82, 0.82):
            mb.cylinder(0.036, 0.012, m["groove"], pos=(cx, -0.005, cz),
                        axis='Y', bevel=0.004, segments=14)
    # Subtle underside bevel base skirt lip
    mb.rounded_box((1.84, 0.055, 1.84), m["navy"], pos=(0.0, -0.422, 0.0),
                   bevel=0.016, segments=2)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "tile_floor_2x2.glb"))


def build_rail_guard_2m(m):
    """2.0m wide along X x 0.85m tall chunky navy & white double-bar safety rail, base Y = 0."""
    root = make_empty("RailGuard2m")
    mb = MeshBuilder("RailGuard", uv_scale=0.6)
    for px in (-0.91, 0.91):
        # Flanged circular foot base strictly at Y = 0
        mb.cylinder(0.115, 0.065, m["navy_dark"], pos=(px, 0.0325, 0.0),
                    axis='Y', bevel=0.016, segments=20)
        # Main vertical chunky navy post
        mb.cylinder(0.076, 0.72, m["navy"], pos=(px, 0.42, 0.0),
                    axis='Y', bevel=0.015, segments=20)
        # White rounded dome cap ending strictly at Y = 0.85
        mb.sphere(0.088, m["white"], pos=(px, 0.775, 0.0),
                  scale=(1.0, 0.85, 1.0), segments=20, rings=12)
    # Double horizontal striped safety bars (alternating navy & white rounded segments)
    for bar_y in (0.36, 0.66):
        segs = [(-0.62, m["white"]), (-0.21, m["navy"]), (0.21, m["white"]), (0.62, m["navy"])]
        for sx, smat in segs:
            mb.rounded_box((0.43, 0.115, 0.105), smat, pos=(sx, bar_y, 0.0),
                           bevel=0.042, segments=3)
        # End collar rings linking bars cleanly into end posts
        for ex in (-0.82, 0.82):
            mb.cylinder(0.066, 0.045, m["white"], pos=(ex, bar_y, 0.0),
                        axis='X', bevel=0.010, segments=16)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "rail_guard_2m.glb"))


def build_wall_trap_panel_2x2(m):
    """2.0m (X) x 2.0m (Y) x 0.35m (Z), bottom at Y = 0, centered on Z=0, socket faces Godot +Z."""
    root = make_empty("WallTrapPanel2x2")
    mb = MeshBuilder("WallTrapPanel", uv_scale=0.5)
    # Outer slate beveled structural frame (Z in [-0.175, +0.175], Y in [0, 2.0])
    mb.rounded_box((2.0, 2.0, 0.35), m["sky_slate"], pos=(0.0, 1.0, 0.0),
                   bevel=0.036, segments=3)
    # Navy top/bottom plinth trims
    mb.rounded_box((2.02, 0.12, 0.37), m["navy"], pos=(0.0, 0.06, 0.0),
                   bevel=0.020, segments=2)
    mb.rounded_box((2.02, 0.12, 0.37), m["navy"], pos=(0.0, 1.94, 0.0),
                   bevel=0.020, segments=2)
    # Front-facing (+Z) recessed electric-cyan rim border
    mb.rounded_box((1.70, 1.66, 0.042), m["cyan"], pos=(0.0, 1.0, 0.158),
                   bevel=0.016, segments=2)
    # Bright cyan-gray mounting square face sitting proud/flush on +Z face (slightly inset vs frame)
    mb.rounded_box((1.54, 1.50, 0.056), m["socket_cyan"], pos=(0.0, 1.0, 0.155),
                   bevel=0.018, segments=2)
    # Subtle mounting crosshair groove lines on socket center
    mb.rounded_box((0.90, 0.025, 0.022), m["groove"], pos=(0.0, 1.0, 0.180), bevel=0.006)
    mb.rounded_box((0.025, 0.90, 0.022), m["groove"], pos=(0.0, 1.0, 0.180), bevel=0.006)
    # 4 subtle metallic corner rivets on +Z mounting square
    for rx in (-0.64, 0.64):
        for ry in (0.38, 1.62):
            mb.sphere(0.042, m["steel"], pos=(rx, ry, 0.178),
                      scale=(1.0, 1.0, 0.52), segments=14, rings=10)
    # Clean rear decorative recess frame (-Z side) so back stays crisp too
    mb.rounded_box((1.66, 1.58, 0.032), m["groove"], pos=(0.0, 1.0, -0.168), bevel=0.012)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "wall_trap_panel_2x2.glb"))


def build_overhead_beam_arch(m):
    """10.0m span (pillars at X=+-4.7m), inner beam bottom STRICTLY at Godot Y = 4.5m!"""
    root = make_empty("OverheadBeamArch")
    mb = MeshBuilder("OverheadBeam", uv_scale=0.35)
    for px in (-4.7, 4.7):
        # Wide navy pillar footing base strictly at Y = 0
        mb.rounded_box((1.10, 0.36, 1.38), m["navy_dark"], pos=(px, 0.18, 0.0),
                       bevel=0.055, segments=3)
        # Main vertical pillar column (Y = 0.32 .. 4.65)
        mb.rounded_box((0.78, 4.45, 1.04), m["white"], pos=(px, 2.48, 0.0),
                       bevel=0.085, segments=3)
        # Alternating navy/cyan safety bands on pillar
        for by, bmat in ((0.75, m["cyan"]), (1.45, m["navy"]), (3.85, m["navy"])):
            mb.rounded_box((0.86, 0.28, 1.12), bmat, pos=(px, by, 0.0),
                           bevel=0.045, segments=2)
        # Upper rounded gantry corner shoulder housing
        mb.rounded_box((1.05, 1.05, 1.28), m["navy"], pos=(px, 4.95, 0.0),
                       bevel=0.14, segments=3)
    # Main overhead cross-beam spanning pillars (inner bottom STRICTLY at Y = 4.50!)
    # Beam height = 0.85 -> center Y = 4.925 (bottom 4.50, top 5.35)
    mb.rounded_box((9.60, 0.85, 1.22), m["navy"], pos=(0.0, 4.925, 0.0),
                   bevel=0.095, segments=3)
    # Crisp white fascia stripes on front (-Z) & back (+Z) faces
    for sz in (-0.61, 0.61):
        mb.rounded_box((8.65, 0.28, 0.08), m["white"], pos=(0.0, 4.925, sz),
                       bevel=0.025, segments=2)
    # Top decorative cyan rail strip
    mb.rounded_box((8.90, 0.14, 0.62), m["cyan"], pos=(0.0, 5.40, 0.0),
                   bevel=0.045, segments=2)
    # 3 clearly marked cyan-trimmed ceiling socket pads on underside (Y = 4.50 facing -Y!)
    for sx in (-3.0, 0.0, 3.0):
        mb.rounded_box((1.72, 0.06, 1.06), m["cyan"], pos=(sx, 4.50, 0.0),
                       bevel=0.018, segments=2)
        mb.rounded_box((1.52, 0.07, 0.88), m["socket_cyan"], pos=(sx, 4.496, 0.0),
                       bevel=0.016, segments=2)
        # 4 tiny socket mounting rivets facing -Y
        for rx in (-0.62, 0.62):
            for rz in (-0.30, 0.30):
                mb.sphere(0.036, m["steel"], pos=(sx + rx, 4.465, rz),
                          scale=(1.0, 0.45, 1.0), segments=12, rings=8)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "overhead_beam_arch.glb"))


def build_obs_sweeper_bar(m):
    """Center hub (base Y=0) + child SweeperArm pivoted at (0, 0.55, 0) spanning 6.4m total."""
    root = make_empty("ObsSweeperBar")
    hub_mb = MeshBuilder("SweeperHub", uv_scale=0.55)
    # Flanged navy anchor base strictly at Y = 0
    hub_mb.cylinder(0.62, 0.14, m["navy"], pos=(0.0, 0.07, 0.0),
                    axis='Y', bevel=0.035, segments=28)
    # Chunky white lower drum
    hub_mb.cylinder(0.46, 0.36, m["white"], pos=(0.0, 0.30, 0.0),
                    axis='Y', bevel=0.045, segments=28)
    # Inner steel spindle shaft rising through pivot
    hub_mb.cylinder(0.28, 0.52, m["navy"], pos=(0.0, 0.62, 0.0),
                    axis='Y', bevel=0.025, segments=24)
    # Gold dome top hub cap
    hub_mb.sphere(0.32, m["sun_gold"], pos=(0.0, 0.88, 0.0),
                  scale=(1.0, 0.62, 1.0), segments=24, rings=14)
    hub_mb.build(parent=root)

    # Child SweeperArm pivoted cleanly at (0, 0.55, 0), spanning 6.4m total (X = -3.2 .. +3.2)!
    arm_mb = MeshBuilder("SweeperArm", uv_scale=0.5)
    # Central arm collar ring
    arm_mb.cylinder(0.34, 0.32, m["navy_dark"], pos=(0.0, 0.0, 0.0),
                    axis='Y', bevel=0.04, segments=24)
    # Striped coral-red & white padded cylinder arm segments
    for side in (-1.0, 1.0):
        segs = [
            (0.62, 0.72, 0.21, m["coral"]),
            (1.30, 0.68, 0.215, m["white"]),
            (1.98, 0.72, 0.22, m["coral"]),
            (2.58, 0.56, 0.225, m["white"]),
        ]
        for cx, length, rad, smat in segs:
            arm_mb.cylinder(rad, length, smat, pos=(side * cx, 0.0, 0.0),
                            axis='X', bevel=0.045, segments=24)
        # Oversized cushioned coral bumper end drum ending cleanly at +-3.20m
        arm_mb.cylinder(0.30, 0.44, m["coral"], pos=(side * 2.94, 0.0, 0.0),
                        axis='X', bevel=0.095, bevel_segs=3, segments=28)
        # Crisp white tip cap cushion
        arm_mb.sphere(0.16, m["white"], pos=(side * 3.12, 0.0, 0.0),
                      scale=(0.50, 1.0, 1.0), segments=18, rings=12)
    arm_mb.build(parent=root, local_pos_g=(0.0, 0.55, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "obs_sweeper_bar.glb"))


def build_obs_seesaw_plank(m):
    """Navy pivot cradle (base Y=0) + child SeesawDeck (4.0m X x 0.38m Y x 7.5m Z) at (0, 0.72, 0)."""
    root = make_empty("ObsSeesawPlank")
    cr_mb = MeshBuilder("SeesawCradle", uv_scale=0.45)
    # Two chunky navy A-frame cradle pedestals along Z under axle X=0 (spaced cleanly near plank edges)
    for sz in (-1.55, 1.55):
        cr_mb.rounded_box((1.36, 0.16, 0.62), m["navy_dark"], pos=(0.0, 0.08, sz),
                          bevel=0.036, segments=2)
        cr_mb.rounded_box((0.92, 0.58, 0.46), m["navy"], pos=(0.0, 0.41, sz),
                          bevel=0.075, segments=3)
        cr_mb.cylinder(0.24, 0.58, m["chrome"], pos=(0.0, 0.72, sz),
                       axis='Z', bevel=0.035, segments=22)
    # Full center axle bar along Z running under SeesawDeck
    cr_mb.cylinder(0.15, 3.85, m["steel"], pos=(0.0, 0.72, 0.0),
                   axis='Z', bevel=0.02, segments=20)
    # Connecting ground spine runner tying both cradles cleanly
    cr_mb.rounded_box((0.52, 0.14, 3.55), m["navy_dark"], pos=(0.0, 0.07, 0.0),
                      bevel=0.028, segments=2)
    cr_mb.build(parent=root)

    # Child SeesawDeck (4.0m X x 0.38m Y x 7.5m Z) pivoted cleanly at (0, 0.72, 0)
    dk_mb = MeshBuilder("SeesawDeck", uv_scale=0.4)
    # Main sunshine-gold beveled deck
    dk_mb.rounded_box((4.0, 0.38, 7.5), m["sun_gold"], pos=(0.0, 0.0, 0.0),
                      bevel=0.068, segments=3)
    # Crisp white center running stripe along Z
    dk_mb.rounded_box((0.56, 0.042, 7.22), m["white"], pos=(0.0, 0.176, 0.0),
                      bevel=0.015, segments=2)
    # Coral-red padded side edge bumper rails (+X and -X)
    for sx in (-1.94, 1.94):
        dk_mb.rounded_box((0.20, 0.24, 7.18), m["coral"], pos=(sx, 0.06, 0.0),
                          bevel=0.055, segments=3)
    # White tactile grip rib strips near +Z and -Z deck entries
    for sz in (-3.15, -2.55, 2.55, 3.15):
        for sx in (-1.12, 1.12):
            dk_mb.rounded_box((1.12, 0.032, 0.20), m["white"], pos=(sx, 0.179, sz),
                              bevel=0.012, segments=2)
    # Subtle navy center pivot saddle beneath deck
    dk_mb.rounded_box((0.56, 0.12, 3.20), m["navy"], pos=(0.0, -0.20, 0.0),
                      bevel=0.03, segments=2)
    dk_mb.build(parent=root, local_pos_g=(0.0, 0.72, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "obs_seesaw_plank.glb"))


def build_obs_bumper_pillar(m):
    """1.5m diameter x 1.8m tall tangerine & white ringed elastic bumper cylinder, base Y=0."""
    root = make_empty("ObsBumperPillar")
    mb = MeshBuilder("BumperPillar", uv_scale=0.55)
    # Navy flanged base ring (Y = 0 .. 0.18)
    mb.cylinder(0.75, 0.18, m["navy"], pos=(0.0, 0.09, 0.0),
                axis='Y', bevel=0.045, segments=32)
    # Inner core cylinder
    mb.cylinder(0.56, 1.38, m["navy_dark"], pos=(0.0, 0.85, 0.0),
                axis='Y', bevel=0.02, segments=28)
    # Alternating chunky bulging elastic cushion rings (diameter ~1.5m!)
    rings = [
        (0.36, 0.64, 0.155, m["tangerine"]),
        (0.66, 0.61, 0.145, m["white"]),
        (0.96, 0.65, 0.155, m["tangerine"]),
        (1.26, 0.61, 0.145, m["white"]),
    ]
    for ry, maj_r, min_r, rmat in rings:
        mb.torus(maj_r - min_r * 0.25, min_r, rmat, pos=(0.0, ry, 0.0),
                 axis='Y', major_seg=32, minor_seg=14, scale=(1.0, 1.08, 1.0))
    # Rounded dome tangerine cap reaching strictly Y = 1.80m
    mb.sphere(0.66, m["tangerine"], pos=(0.0, 1.44, 0.0),
              scale=(1.0, 0.545, 1.0), segments=32, rings=16)
    # Crisp white ring emblem on top dome
    mb.torus(0.34, 0.045, m["white"], pos=(0.0, 1.71, 0.0),
             axis='Y', major_seg=28, minor_seg=10)
    mb.sphere(0.14, m["sun_gold"], pos=(0.0, 1.755, 0.0),
              scale=(1.0, 0.38, 1.0), segments=18, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "obs_bumper_pillar.glb"))


def build_obs_pusher_gate(m):
    """3.8m (X) x 2.2m (Y) x 0.7m (Z) chunky turquoise & coral striped sliding barrier, base Y=0."""
    root = make_empty("ObsPusherGate")
    mb = MeshBuilder("PusherGate", uv_scale=0.45)
    # Dark navy heavy base rail sled (Y = 0 .. 0.22)
    mb.rounded_box((3.72, 0.22, 0.66), m["navy"], pos=(0.0, 0.11, 0.0),
                   bevel=0.045, segments=2)
    # Main chunky electric-cyan barrier body (Y = 0.20 .. 2.12)
    mb.rounded_box((3.56, 1.92, 0.62), m["cyan"], pos=(0.0, 1.16, 0.0),
                   bevel=0.095, segments=3)
    # Bold vertical coral warning stripe blocks wrapped across front & back
    for sx in (-1.05, 0.0, 1.05):
        mb.rounded_box((0.46, 1.66, 0.67), m["coral"], pos=(sx, 1.18, 0.0),
                       bevel=0.042, segments=2)
    # Cushioned white side bumper strips on pushing faces (-X and +X) reaching X = +-1.90 (3.8m total)
    for side in (-1.0, 1.0):
        mb.rounded_box((0.20, 1.68, 0.70), m["white"], pos=(side * 1.80, 1.18, 0.0),
                       bevel=0.068, segments=3)
    # Top rounded navy safety trim bar reaching Y = 2.20m
    mb.rounded_box((3.20, 0.16, 0.42), m["white"], pos=(0.0, 2.12, 0.0),
                   bevel=0.055, segments=3)
    # Cute coral bumper rivets on top corners
    for sx in (-1.35, 1.35):
        mb.sphere(0.085, m["sun_gold"], pos=(sx, 2.15, 0.0),
                  scale=(1.0, 0.65, 1.0), segments=16, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "obs_pusher_gate.glb"))


def build_checkpoint_arch(m):
    """10.0m span mint-turquoise & white checkpoint arch, base Y=0."""
    root = make_empty("CheckpointArch")
    mb = MeshBuilder("CheckpointArch", uv_scale=0.35)
    for px in (-4.7, 4.7):
        # Flanged circular/rounded foot base strictly at Y = 0
        mb.cylinder(0.68, 0.30, m["navy"], pos=(px, 0.15, 0.0),
                    axis='Y', bevel=0.06, segments=24)
        # Candy-striped rounded turquoise & white pillar segments up to Y = 4.6
        for i in range(6):
            sy = 0.65 + i * 0.68
            smat = m["cyan"] if i % 2 == 0 else m["white"]
            mb.cylinder(0.46, 0.70, smat, pos=(px, sy, 0.0),
                        axis='Y', bevel=0.055, segments=24)
        # Rounded white cap dome finial above top beam
        mb.sphere(0.56, m["cyan_glow"], pos=(px, 5.45, 0.0),
                  scale=(1.0, 0.92, 1.0), segments=22, rings=14)
        mb.torus(0.52, 0.08, m["white"], pos=(px, 5.05, 0.0),
                 axis='Y', major_seg=24, minor_seg=10)
    # Chunky overhead turquoise & white arch bar (bottom clearance Y = 4.55)
    mb.rounded_box((9.8, 0.88, 0.98), m["cyan"], pos=(0.0, 4.99, 0.0),
                   bevel=0.18, segments=4)
    # Crisp white center sign fascia on both front & back
    for sz in (-0.49, 0.49):
        mb.rounded_box((5.6, 0.48, 0.10), m["white"], pos=(0.0, 4.99, sz),
                       bevel=0.04, segments=2)
        # Playful glowing cyan chevron pips pointing forward (-Z) on side strips
        for cx in (-3.6, 3.6):
            mb.sphere(0.18, m["sun_gold"], pos=(cx, 4.99, sz),
                      scale=(1.0, 1.0, 0.42), segments=16, rings=10)
    # Soft glowing cyan underside beacon strip
    mb.rounded_box((8.0, 0.08, 0.34), m["cyan_glow"], pos=(0.0, 4.55, 0.0),
                   bevel=0.03, segments=2)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "checkpoint_arch.glb"))


def build_finish_crown_arch(m):
    """10.0m span coral-red & white checkered finish arch + child CrownMesh pivoted above center."""
    root = make_empty("FinishCrownArch")
    mb = MeshBuilder("FinishArch", uv_scale=0.35)
    for px in (-4.7, 4.7):
        mb.rounded_box((1.22, 0.34, 1.38), m["navy"], pos=(px, 0.17, 0.0),
                       bevel=0.06, segments=3)
        for i in range(6):
            sy = 0.70 + i * 0.68
            smat = m["coral"] if i % 2 == 0 else m["white"]
            mb.cylinder(0.48, 0.70, smat, pos=(px, sy, 0.0),
                        axis='Y', bevel=0.05, segments=24)
        # Decorative gold finial orbs flanking the arch
        mb.cylinder(0.56, 0.24, m["navy"], pos=(px, 4.98, 0.0),
                    axis='Y', bevel=0.04, segments=24)
        mb.sphere(0.42, m["crown_gold"], pos=(px, 5.45, 0.0), segments=22, rings=14)
    # Main top banner beam
    mb.rounded_box((9.85, 1.02, 1.06), m["navy"], pos=(0.0, 5.05, 0.0),
                   bevel=0.14, segments=3)
    # Crisp coral-red & white checkered finish banner tiles across front (-Z) & back (+Z)
    cols = 10
    rows = 2
    cw = 8.4 / cols
    ch = 0.38
    for sz in (-0.525, 0.525):
        for r in range(rows):
            for c in range(cols):
                cx = -4.2 + (c + 0.5) * cw
                cy = 4.86 + r * ch
                tile_mat = m["coral"] if (r + c) % 2 == 0 else m["white"]
                mb.rounded_box((cw * 0.96, ch * 0.94, 0.09), tile_mat,
                               pos=(cx, cy, sz), bevel=0.018, segments=2)
    # Center circular golden pedestal plinth on top of beam (Crown floats/spins right above!)
    mb.cylinder(0.85, 0.26, m["coral"], pos=(0.0, 5.64, 0.0),
                axis='Y', bevel=0.045, segments=28)
    mb.cylinder(0.62, 0.16, m["crown_gold"], pos=(0.0, 5.80, 0.0),
                axis='Y', bevel=0.035, segments=28)
    mb.build(parent=root)

    # Child CrownMesh: giant gleaming sunshine-gold 3D Crown pivoted cleanly at (0, 6.60, 0)!
    cr = MeshBuilder("CrownMesh", uv_scale=0.55)
    # Base royal cushion rim torus
    cr.torus(0.76, 0.16, m["crown_gold"], pos=(0.0, -0.45, 0.0),
             axis='Y', major_seg=32, minor_seg=14)
    # Slight flared cylindrical band
    cr.cylinder(0.86, 0.56, m["crown_gold"], r_bottom=0.74, pos=(0.0, -0.16, 0.0),
                axis='Y', bevel=0.04, segments=32)
    # Velvet coral rounded inner dome cushion
    cr.sphere(0.68, m["coral"], pos=(0.0, -0.10, 0.0),
              scale=(1.0, 0.65, 1.0), segments=24, rings=14)
    # 5 bold rounded crown points + gold orb tips + colorful band gems
    gem_mats = [m["coral"], m["cyan"], m["white"], m["coral"], m["cyan"]]
    for i in range(5):
        ang = (i / 5.0) * 2.0 * math.pi
        px, pz = math.cos(ang) * 0.80, math.sin(ang) * 0.80
        tx, tz = math.cos(ang) * 0.96, math.sin(ang) * 0.96
        # Tapered point strut
        cr.tube([(px, 0.02, pz), (tx, 0.55, tz)], [0.22, 0.09], m["crown_gold"], sides=14)
        # Crown point orb tip
        cr.sphere(0.145, m["crown_gold"], pos=(tx, 0.62, tz), segments=16, rings=12)
        # Bright gem nestled on the crown rim
        gx, gz = math.cos(ang) * 0.91, math.sin(ang) * 0.91
        cr.sphere(0.135, gem_mats[i], pos=(gx, -0.42, gz), segments=16, rings=12)
    cr.build(parent=root, local_pos_g=(0.0, 6.60, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "finish_crown_arch.glb"))


def build_bg_cloud(m):
    """Puffy stylized rounded 3D toy cloud (~5m wide, pure soft white)."""
    root = make_empty("BgCloud")
    mb = MeshBuilder("BgCloud", uv_scale=0.3)
    lobes = [
        (0.0, 0.35, 0.0, 1.25, 0.96, 0.98),
        (-1.18, 0.12, 0.12, 0.96, 0.80, 0.84),
        (1.20, 0.18, -0.08, 1.02, 0.84, 0.88),
        (-2.02, -0.18, -0.04, 0.68, 0.60, 0.68),
        (2.05, -0.16, 0.10, 0.72, 0.62, 0.70),
        (-0.55, 0.72, -0.18, 0.78, 0.68, 0.72),
        (0.62, 0.66, 0.22, 0.72, 0.64, 0.70),
    ]
    for lx, ly, lz, sx, sy, sz in lobes:
        mb.sphere(1.0, m["cloud"], pos=(lx, ly, lz), scale=(sx, sy, sz),
                  segments=22, rings=14)
    # Soft gently flattened cloud underside cushion
    mb.rounded_box((4.1, 0.70, 1.48), m["cloud"], pos=(0.0, -0.32, 0.0),
                   bevel=0.34, segments=4)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "bg_cloud.glb"))


def build_bg_floating_island(m):
    """Pastel mint/sky-blue stepped toy block hill (~6m wide x 5m tall)."""
    root = make_empty("BgFloatingIsland")
    mb = MeshBuilder("BgFloatingIsland", uv_scale=0.28)
    # Stepped soft sky-blue underside block pyramid tiers (bottom Y ~ -2.5 .. +1.2)
    tiers = [
        (0.0, -1.95, 0.0, 2.2, 1.1, 1.9, m["sky_bg_dark"]),
        (0.0, -0.95, 0.0, 3.8, 1.2, 3.2, m["sky_bg"]),
        (0.0, 0.25, 0.0, 5.2, 1.4, 4.4, m["sky_bg"]),
    ]
    for tx, ty, tz, w, h, d, tmat in tiers:
        mb.rounded_box((w, h, d), tmat, pos=(tx, ty, tz), bevel=0.26, segments=4)
    # Thick pastel mint grassy cushion top cap (Y ~ 0.9 .. 1.9)
    mb.rounded_box((6.0, 1.05, 5.0), m["mint_bg"], pos=(0.0, 1.38, 0.0),
                   bevel=0.36, segments=4, bulge=0.06)
    # Cute rounded pastel toy hills / nub mounds on top
    mb.sphere(1.25, m["mint_bg"], pos=(-1.1, 1.95, -0.4),
              scale=(1.15, 0.65, 1.05), segments=22, rings=14)
    mb.sphere(0.95, m["mint_bg"], pos=(1.35, 1.90, 0.55),
              scale=(1.05, 0.62, 1.10), segments=20, rings=12)
    # Subtle soft white toy stepping pebbles / accent cloud puff tuft
    mb.rounded_box((1.35, 0.55, 1.25), m["cloud"], pos=(0.45, 2.02, -0.95),
                   bevel=0.22, segments=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "bg_floating_island.glb"))


# ---------------------------------------------------------------------------
# E. 6 Core Orcs Must Die! Surface-Snap Traps (~1.82m x 1.82m footprint!)
# ---------------------------------------------------------------------------
def build_trap_spring_flipper(m):
    """Floor trap, origin bottom-center Y=0, FlipperPlate hinged at +Z edge, chevron points -Z!"""
    root = make_empty("TrapSpringFlipper")
    base = MeshBuilder("SpringBase", uv_scale=0.6)
    # Kinetic tangerine beveled outer square frame (1.82m x 1.82m, bottom strictly at Y=0)
    base.rounded_box((1.82, 0.14, 1.82), m["tangerine"], pos=(0.0, 0.07, 0.0),
                     bevel=0.042, segments=3)
    # Dark recessed interior spring pit floor
    base.rounded_box((1.42, 0.09, 1.42), m["dark_pit"], pos=(0.0, 0.105, 0.0),
                     bevel=0.015, segments=2)
    # 4 navy corner guard bumpers (outer edge strictly +-0.91 => 1.82m footprint)
    for cx in (-0.78, 0.78):
        for cz in (-0.78, 0.78):
            base.rounded_box((0.26, 0.18, 0.26), m["navy"], pos=(cx, 0.09, cz),
                             bevel=0.045, segments=2)
    # Rear hinge axle mounts along +Z edge (Z = +0.76, Y = 0.15)
    for hx in (-0.54, 0.54):
        base.cylinder(0.085, 0.24, m["navy"], pos=(hx, 0.16, 0.76),
                      axis='X', bevel=0.02, segments=18)
    base.cylinder(0.048, 1.48, m["chrome"], pos=(0.0, 0.16, 0.76),
                  axis='X', bevel=0.01, segments=16)
    # Coiled metallic silver helical spring sitting inside pit (visible when hinged!)
    spring_pts = []
    steps = 44
    for i in range(steps):
        t = i / (steps - 1)
        ang = t * 2.0 * math.pi * 3.5
        r = 0.36
        spring_pts.append((math.cos(ang) * r, 0.10 + t * 0.12, -0.10 + math.sin(ang) * r))
    base.tube(spring_pts, 0.040, m["chrome"], sides=10)
    base.build(parent=root)

    # Child FlipperPlate hinged strictly at rear edge (+Z = +0.76, Y = 0.16)!
    # Extends forward to Z_local = -1.52 (so world Z goes from +0.76 to -0.76!).
    # Rotating FlipperPlate.rotation.x POSITIVE (+0 -> +1.0 rad) flips the -Z front UPWARD!
    fp = MeshBuilder("FlipperPlate", uv_scale=0.6)
    fp.rounded_box((1.50, 0.11, 1.52), m["tangerine"], pos=(0.0, 0.055, -0.76),
                   bevel=0.032, segments=3)
    # Navy recessed inset pad plate
    fp.rounded_box((1.24, 0.045, 1.24), m["navy"], pos=(0.0, 0.102, -0.76),
                   bevel=0.016, segments=2)
    # Crisp bold white & gold chevron arrows pointing -Z forward!
    fp.chevron_xz(0.92, 0.56, 0.22, 0.048, m["white"], pos=(0.0, 0.122, -0.96), dir_sign=-1.0)
    fp.chevron_xz(0.76, 0.44, 0.18, 0.048, m["sun_gold"], pos=(0.0, 0.122, -0.44), dir_sign=-1.0)
    # Hinge knuckle sleeves hugging rear axle cleanly at local (0, 0, 0)
    for hx in (-0.28, 0.28):
        fp.cylinder(0.088, 0.22, m["steel"], pos=(hx, 0.0, 0.0),
                    axis='X', bevel=0.018, segments=16)
    fp.build(parent=root, local_pos_g=(0.0, 0.16, 0.76))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_spring_flipper.glb"))


def build_trap_ice_slip(m):
    """Floor trap, origin bottom-center Y=0, glossy crystalline ice pad + frosted chevrons pointing -Z."""
    root = make_empty("TrapIceSlip")
    mb = MeshBuilder("IceSlip", uv_scale=0.6)
    # Crisp chamfered ice-white / navy rim frame (1.82m x 1.82m, bottom Y=0)
    mb.rounded_box((1.82, 0.095, 1.82), m["navy"], pos=(0.0, 0.0475, 0.0),
                   bevel=0.032, segments=3)
    mb.rounded_box((1.74, 0.112, 1.74), m["ice_frost"], pos=(0.0, 0.056, 0.0),
                   bevel=0.035, segments=3)
    # Glossy ice-blue crystalline slab
    mb.rounded_box((1.58, 0.125, 1.58), m["ice"], pos=(0.0, 0.0625, 0.0),
                   bevel=0.036, segments=3)
    # Subtle inner deep-ice sheen strips for crystalline refraction look
    for sx in (-0.42, 0.42):
        mb.rounded_box((0.26, 0.025, 1.38), m["ice_deep"], pos=(sx, 0.118, 0.0),
                       bevel=0.012, segments=2)
    # 3 crisp rounded frosted white chevron ribs pointing -Z forward!
    for cz in (-0.42, 0.04, 0.48):
        mb.chevron_xz(1.16, 0.40, 0.17, 0.042, m["ice_frost"], pos=(0.0, 0.115, cz),
                      dir_sign=-1.0, bevel=0.018)
    # Cute crystalline facet bumps at the 4 corners
    for cx in (-0.72, 0.72):
        for cz in (-0.72, 0.72):
            mb.sphere(0.11, m["ice_frost"], pos=(cx, 0.115, cz),
                      scale=(1.0, 0.48, 1.0), segments=6, rings=4, smooth=False)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_TRAPS, "trap_ice_slip.glb"))


def build_trap_turbo_boost(m):
    """Floor trap, origin bottom-center Y=0, navy-framed sunshine-gold belt + 3 chevrons pointing -Z."""
    root = make_empty("TrapTurboBoost")
    mb = MeshBuilder("TurboBoost", uv_scale=0.6)
    # Low navy base plate (1.82m x 1.82m, bottom Y=0)
    mb.rounded_box((1.82, 0.095, 1.82), m["navy"], pos=(0.0, 0.0475, 0.0),
                   bevel=0.030, segments=2)
    # Sleek left & right side bumper rails
    for sx in (-0.80, 0.80):
        mb.rounded_box((0.22, 0.17, 1.80), m["navy"], pos=(sx, 0.085, 0.0),
                       bevel=0.048, segments=3)
        # Side electric-cyan speed pips
        for pz in (-0.52, 0.0, 0.52):
            mb.rounded_box((0.10, 0.036, 0.24), m["cyan_glow"], pos=(sx, 0.165, pz),
                           bevel=0.012, segments=2)
    # Sunshine-yellow conveyor belt deck
    mb.rounded_box((1.38, 0.125, 1.56), m["sun_gold"], pos=(0.0, 0.072, 0.0),
                   bevel=0.025, segments=3)
    # Rounded chrome end rollers at -Z and +Z edges
    for rz in (-0.80, 0.80):
        mb.cylinder(0.082, 1.46, m["chrome"], pos=(0.0, 0.082, rz),
                    axis='X', bevel=0.018, segments=22)
    # 3 crisp alternating white & kinetic-tangerine chevrons pointing -Z forward!
    chev_specs = [(-0.46, m["white"]), (0.02, m["tangerine"]), (0.50, m["white"])]
    for cz, cmat in chev_specs:
        mb.chevron_xz(1.12, 0.38, 0.165, 0.045, cmat, pos=(0.0, 0.120, cz),
                      dir_sign=-1.0, bevel=0.016)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_TRAPS, "trap_turbo_boost.glb"))


def build_trap_boxing_wall(m):
    """Wall trap, origin back-center strictly at Godot Z=0, punches forward along Godot +Z!"""
    root = make_empty("TrapBoxingWall")
    base = MeshBuilder("BoxingPlate", uv_scale=0.6)
    # Electric-cyan square mounting plate (1.80m x 1.80m, back face STRICTLY at Z=0.0!)
    base.rounded_box((1.80, 1.80, 0.16), m["cyan"], pos=(0.0, 0.0, 0.08),
                     bevel=0.045, segments=3)
    # Navy border framing corners & bolts
    for cx in (-0.74, 0.74):
        for cy in (-0.74, 0.74):
            base.cylinder(0.11, 0.10, m["navy"], pos=(cx, cy, 0.16),
                          axis='Z', bevel=0.024, segments=18)
            base.sphere(0.048, m["chrome"], pos=(cx, cy, 0.215),
                        scale=(1.0, 1.0, 0.55), segments=14, rings=8)
    # White circular launch bezel ring
    base.torus(0.56, 0.068, m["white"], pos=(0.0, 0.0, 0.168),
               axis='Z', major_seg=28, minor_seg=12)
    base.cylinder(0.50, 0.06, m["navy_dark"], pos=(0.0, 0.0, 0.145),
                  axis='Z', bevel=0.015, segments=24)
    base.build(parent=root)

    # Separate child ScissorSpring pivoted at Z=0.16 so Godot can scale.z cleanly!
    sc = MeshBuilder("ScissorSpring", uv_scale=0.8)
    # Criss-cross X pantograph scissor bars extending local Z = 0 .. +0.44
    for sy in (-0.20, 0.20):
        sc.rounded_box((0.065, 0.045, 0.56), m["chrome"], pos=(0.0, sy, 0.22),
                       rot_deg=(0, 38, 0), bevel=0.014, segments=2)
        sc.rounded_box((0.065, 0.045, 0.56), m["steel"], pos=(0.0, sy, 0.22),
                       rot_deg=(0, -38, 0), bevel=0.014, segments=2)
    # Second crossed diagonal set along Y-Z
    for sx in (-0.16, 0.16):
        sc.rounded_box((0.052, 0.052, 0.52), m["chrome"], pos=(sx, 0.0, 0.22),
                       rot_deg=(34, 0, 0), bevel=0.014, segments=2)
        sc.rounded_box((0.052, 0.052, 0.52), m["steel"], pos=(sx, 0.0, 0.22),
                       rot_deg=(-34, 0, 0), bevel=0.014, segments=2)
    sc.cylinder(0.10, 0.06, m["navy"], pos=(0.0, 0.0, 0.22), axis='Y', segments=16)
    sc.build(parent=root, local_pos_g=(0.0, 0.0, 0.16))

    # Child GloveHead pivoted at (0, 0, +0.60): oversized glossy coral-red cartoonish boxing glove!
    gl = MeshBuilder("GloveHead", uv_scale=0.55)
    # White padded wrist cuff (local Z = -0.06 .. +0.20)
    gl.cylinder(0.32, 0.28, m["white"], r_bottom=0.27, pos=(0.0, 0.0, 0.08),
                axis='Z', bevel=0.055, bevel_segs=3, segments=26)
    gl.torus(0.30, 0.040, m["coral"], pos=(0.0, 0.0, 0.04),
             axis='Z', major_seg=24, minor_seg=10)
    # Main plump glossy coral-red knuckle dome body (local Z = +0.18 .. +0.96)
    gl.sphere(0.46, m["coral"], pos=(0.0, 0.02, 0.50),
              scale=(1.02, 0.94, 1.06), segments=28, rings=18)
    # Sculpted plump rounded front knuckle pad puff facing +Z
    gl.sphere(0.38, m["coral"], pos=(0.0, 0.04, 0.72),
              scale=(1.10, 0.88, 0.74), segments=24, rings=16)
    # Cartoonish tucked plump thumb lobe on side (+X)
    gl.sphere(0.22, m["coral"], pos=(0.40, -0.10, 0.44),
              rot_deg=(12, -18, 0), scale=(0.82, 0.88, 1.38), segments=20, rings=14)
    # Crisp white speed-stripe cuff accent across glove back
    gl.rounded_box((0.26, 0.14, 0.08), m["white"], pos=(0.0, -0.26, 0.26),
                   bevel=0.035, segments=2)
    gl.build(parent=root, local_pos_g=(0.0, 0.0, 0.60))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_boxing_wall.glb"))


def build_trap_wind_turbine(m):
    """Wall trap, origin back-center strictly at Godot Z=0, blows forward along Godot +Z!"""
    root = make_empty("TrapWindTurbine")
    base = MeshBuilder("TurbineCowling", uv_scale=0.55)
    # Electric-cyan square mounting plate (1.80m x 1.80m, back strictly at Z=0.0!)
    base.rounded_box((1.80, 1.80, 0.15), m["cyan"], pos=(0.0, 0.0, 0.075),
                     bevel=0.045, segments=3)
    # 4 corner bolts
    for cx in (-0.74, 0.74):
        for cy in (-0.74, 0.74):
            base.cylinder(0.10, 0.10, m["navy"], pos=(cx, cy, 0.15),
                          axis='Z', bevel=0.022, segments=16)
            base.sphere(0.045, m["chrome"], pos=(cx, cy, 0.205),
                        scale=(1.0, 1.0, 0.55), segments=12, rings=8)
    # Dark interior airflow backing disc
    base.cylinder(0.68, 0.12, m["navy_dark"], pos=(0.0, 0.0, 0.16),
                  axis='Z', bevel=0.02, segments=32)
    # Hollow cylindrical electric-cyan turbine shroud cowling (built from thick ring segments!)
    shroud_r = 0.72
    wall_t = 0.105
    base.torus(shroud_r, wall_t, m["cyan"], pos=(0.0, 0.0, 0.32),
               axis='Z', major_seg=36, minor_seg=14, scale=(1.0, 1.0, 2.25))
    # Flared bright white & navy front intake/outflow lip rim
    base.torus(0.75, 0.072, m["white"], pos=(0.0, 0.0, 0.58),
               axis='Z', major_seg=36, minor_seg=12)
    base.torus(0.77, 0.036, m["navy"], pos=(0.0, 0.0, 0.62),
               axis='Z', major_seg=36, minor_seg=10)
    # Inner rear hub shaft housing
    base.cylinder(0.15, 0.24, m["steel"], pos=(0.0, 0.0, 0.24),
                  axis='Z', bevel=0.02, segments=20)
    base.build(parent=root)

    # Child FanBlades pivoted at hub center (0, 0, +0.44), spins around local Z!
    fb = MeshBuilder("FanBlades", uv_scale=0.6)
    # Spinner nose cone hub
    fb.cylinder(0.20, 0.16, m["navy"], pos=(0.0, 0.0, -0.02),
                axis='Z', bevel=0.03, segments=24)
    fb.sphere(0.19, m["sun_gold"], pos=(0.0, 0.0, 0.06),
              scale=(1.0, 1.0, 0.92), segments=22, rings=14)
    # 4 pitched aerodynamic rounded white & sunshine-yellow propeller blades
    for i in range(4):
        ang_deg = i * 90.0
        ang_rad = math.radians(ang_deg)
        ca, sa = math.cos(ang_rad), math.sin(ang_rad)
        bmat = m["white"] if i % 2 == 0 else m["sun_gold"]
        # Pitched airfoil blade pivoted around hub
        fb.rounded_box((0.56, 0.24, 0.055), bmat,
                       pos=(ca * 0.36, sa * 0.36, 0.0),
                       rot_deg=(24.0 * math.cos(ang_rad), -24.0 * math.sin(ang_rad), ang_deg),
                       bevel=0.022, segments=3, bulge=0.14)
        # Blade root shank
        fb.cylinder(0.052, 0.18, m["chrome"],
                    pos=(ca * 0.16, sa * 0.16, -0.01),
                    rot_deg=(0, 0, ang_deg), axis='X', segments=14)
    fb.build(parent=root, local_pos_g=(0.0, 0.0, 0.44))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_wind_turbine.glb"))


def build_trap_pendulum_mallet(m):
    """Overhead ceiling trap: origin strictly at Y=0, hangs DOWN to Y=-3.4m, swings around local X!"""
    root = make_empty("TrapPendulumMallet")
    br = MeshBuilder("PendulumMount", uv_scale=0.55)
    # Heavy navy ceiling mount plate (top face STRICTLY at Godot Y = 0.0!)
    br.rounded_box((1.78, 0.16, 1.38), m["navy"], pos=(0.0, -0.08, 0.0),
                   bevel=0.042, segments=3)
    # Cyan accent inner collar plate
    br.rounded_box((1.46, 0.08, 1.06), m["cyan"], pos=(0.0, -0.15, 0.0),
                   bevel=0.028, segments=2)
    # 4 corner mounting bolts facing downward
    for bx in (-0.72, 0.72):
        for bz in (-0.50, 0.50):
            br.cylinder(0.075, 0.09, m["chrome"], pos=(bx, -0.17, bz),
                        axis='Y', bevel=0.018, segments=14)
    # Twin sturdy yoke hinge ears descending cleanly below ceiling plate
    for ex in (-0.42, 0.42):
        br.rounded_box((0.14, 0.36, 0.38), m["navy_dark"], pos=(ex, -0.22, 0.0),
                       bevel=0.045, segments=3)
    # Steel pivot axle along X seated cleanly inside yoke (below Y=0)
    br.cylinder(0.092, 1.08, m["chrome"], pos=(0.0, -0.24, 0.0),
                axis='X', bevel=0.02, segments=20)
    br.build(parent=root)

    # Child PendulumArm pivoted strictly at (0, 0, 0)!
    # Cylinder mallet axis is along X (length 1.52m), bottom at ~-3.40m.
    # Swinging PendulumArm.rotation.x swings the mallet sweeping cleanly forward/back along Godot +-Z!
    pa = MeshBuilder("PendulumArm", uv_scale=0.5)
    # Pivot collar block hugging ceiling axle strictly below Y=0
    pa.cylinder(0.16, 0.68, m["coral"], pos=(0.0, -0.24, 0.0),
                axis='X', bevel=0.04, segments=22)
    # Twin chrome steel suspension struts descending to mallet center (Y = -2.82)
    for sx in (-0.22, 0.22):
        pa.cylinder(0.058, 2.58, m["chrome"], pos=(sx, -1.53, 0.0),
                    axis='Y', bevel=0.01, segments=18)
    # Mid-shaft safety collar clamps
    for cy in (-1.02, -1.88):
        pa.rounded_box((0.62, 0.16, 0.22), m["navy"], pos=(0.0, cy, 0.0),
                       bevel=0.042, segments=2)
    # Oversized chunky cylindrical mallet head (radius 0.55m, gold rim 0.58m -> bottom strictly -3.40m!)
    pa.cylinder(0.55, 1.52, m["coral"], pos=(0.0, -2.82, 0.0),
                axis='X', bevel=0.085, bevel_segs=3, segments=32)
    # Gleaming sunshine-gold striking cushion end bands & domed end faces
    for side in (-1.0, 1.0):
        pa.cylinder(0.58, 0.24, m["crown_gold"], pos=(side * 0.58, -2.82, 0.0),
                    axis='X', bevel=0.055, bevel_segs=3, segments=32)
        pa.sphere(0.46, m["crown_gold"], pos=(side * 0.72, -2.82, 0.0),
                  scale=(0.30, 1.0, 1.0), segments=24, rings=14)
        pa.cylinder(0.14, 0.08, m["white"], pos=(side * 0.85, -2.82, 0.0),
                    axis='X', bevel=0.025, segments=18)
    # Center white accent band around mallet middle
    pa.torus(0.545, 0.045, m["white"], pos=(0.0, -2.82, 0.0),
             axis='X', major_seg=32, minor_seg=10)
    pa.build(parent=root, local_pos_g=(0.0, 0.0, 0.0))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_pendulum_mallet.glb"))


# ---------------------------------------------------------------------------
# Asset Manifest & GLB Binary Verification
# ---------------------------------------------------------------------------
ASSET_MANIFEST = [
    # (category, path, builder_fn, required_nodes)
    ("char", os.path.join(DIR_CHARS, "zodiac_block_base.glb"), build_zodiac_block_base,
     ["Torso", "BellyPanel", "HeadPivot", "HeadBlock", "FacePlate",
      "EyeL", "EyeR", "CheekL", "CheekR", "HeadSlot", "ArmL", "ArmR", "LegL", "LegR", "BackSlot"]),
    # 6 Headgear
    ("head", os.path.join(DIR_COSMETICS, "head_dragon.glb"), build_head_dragon, ["DragonHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_tiger.glb"), build_head_tiger, ["TigerHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_rabbit.glb"), build_head_rabbit, ["RabbitHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_ox.glb"), build_head_ox, ["OxHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_rooster.glb"), build_head_rooster, ["RoosterHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_pig.glb"), build_head_pig, ["PigHeadgear"]),
    # 7 Back accessories
    ("back", os.path.join(DIR_COSMETICS, "back_dragon_wings.glb"), build_back_dragon_wings, ["DragonWings"]),
    ("back", os.path.join(DIR_COSMETICS, "back_tiger_tail.glb"), build_back_tiger_tail, ["TigerTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_rabbit_tail.glb"), build_back_rabbit_tail, ["RabbitTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_ox_tail.glb"), build_back_ox_tail, ["OxTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_rooster_wings.glb"), build_back_rooster_wings, ["RoosterWings"]),
    ("back", os.path.join(DIR_COSMETICS, "back_pig_tail.glb"), build_back_pig_tail, ["PigTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_windup_key.glb"), build_back_windup_key, ["WindupKey"]),
    # 12 Course pieces
    ("course", os.path.join(DIR_COURSE, "tile_floor_2x2.glb"), build_tile_floor_2x2, ["TileFloor"]),
    ("course", os.path.join(DIR_COURSE, "rail_guard_2m.glb"), build_rail_guard_2m, ["RailGuard"]),
    ("course", os.path.join(DIR_COURSE, "wall_trap_panel_2x2.glb"), build_wall_trap_panel_2x2, ["WallTrapPanel"]),
    ("course", os.path.join(DIR_COURSE, "overhead_beam_arch.glb"), build_overhead_beam_arch, ["OverheadBeam"]),
    ("course", os.path.join(DIR_COURSE, "obs_sweeper_bar.glb"), build_obs_sweeper_bar, ["SweeperHub", "SweeperArm"]),
    ("course", os.path.join(DIR_COURSE, "obs_seesaw_plank.glb"), build_obs_seesaw_plank, ["SeesawCradle", "SeesawDeck"]),
    ("course", os.path.join(DIR_COURSE, "obs_bumper_pillar.glb"), build_obs_bumper_pillar, ["BumperPillar"]),
    ("course", os.path.join(DIR_COURSE, "obs_pusher_gate.glb"), build_obs_pusher_gate, ["PusherGate"]),
    ("course", os.path.join(DIR_COURSE, "checkpoint_arch.glb"), build_checkpoint_arch, ["CheckpointArch"]),
    ("course", os.path.join(DIR_COURSE, "finish_crown_arch.glb"), build_finish_crown_arch, ["FinishArch", "CrownMesh"]),
    ("course", os.path.join(DIR_COURSE, "bg_cloud.glb"), build_bg_cloud, ["BgCloud"]),
    ("course", os.path.join(DIR_COURSE, "bg_floating_island.glb"), build_bg_floating_island, ["BgFloatingIsland"]),
    # 6 Traps
    ("trap", os.path.join(DIR_TRAPS, "trap_spring_flipper.glb"), build_trap_spring_flipper, ["SpringBase", "FlipperPlate"]),
    ("trap", os.path.join(DIR_TRAPS, "trap_ice_slip.glb"), build_trap_ice_slip, ["IceSlip"]),
    ("trap", os.path.join(DIR_TRAPS, "trap_turbo_boost.glb"), build_trap_turbo_boost, ["TurboBoost"]),
    ("trap", os.path.join(DIR_TRAPS, "trap_boxing_wall.glb"), build_trap_boxing_wall, ["BoxingPlate", "ScissorSpring", "GloveHead"]),
    ("trap", os.path.join(DIR_TRAPS, "trap_wind_turbine.glb"), build_trap_wind_turbine, ["TurbineCowling", "FanBlades"]),
    ("trap", os.path.join(DIR_TRAPS, "trap_pendulum_mallet.glb"), build_trap_pendulum_mallet, ["PendulumMount", "PendulumArm"]),
]


def parse_glb_info(filepath):
    size = os.path.getsize(filepath)
    with open(filepath, "rb") as f:
        header = f.read(12)
        magic, version, total_len = struct.unpack("<4sII", header)
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        json_bytes = f.read(chunk_len)
    assert magic == b"glTF", f"Bad magic in {filepath}: {magic}"
    assert version == 2, f"Bad glTF version in {filepath}: {version}"
    assert size > 2048, f"GLB too small ({size}B): {filepath}"
    gltf = json.loads(json_bytes.decode("utf-8"))
    nodes = gltf.get("nodes", [])
    node_names = [n.get("name", "") for n in nodes]
    meshes = gltf.get("meshes", [])
    has_texcoord0 = all(
        "TEXCOORD_0" in prim.get("attributes", {})
        for mesh in meshes for prim in mesh.get("primitives", [])
    )
    has_normals = all(
        "NORMAL" in prim.get("attributes", {})
        for mesh in meshes for prim in mesh.get("primitives", [])
    )
    # Compute rough world Y-up bounds from POSITION accessor min/max + node translation chain
    accessors = gltf.get("accessors", [])
    g_min = [1e9, 1e9, 1e9]
    g_max = [-1e9, -1e9, -1e9]
    child_to_parent = {}
    for idx, n in enumerate(nodes):
        for c in n.get("children", []):
            child_to_parent[c] = idx

    def world_translation(idx):
        t = [0.0, 0.0, 0.0]
        cur = idx
        while cur is not None:
            nt = nodes[cur].get("translation", [0.0, 0.0, 0.0])
            t[0] += nt[0]
            t[1] += nt[1]
            t[2] += nt[2]
            cur = child_to_parent.get(cur)
        return t

    for idx, n in enumerate(nodes):
        if "mesh" in n:
            wt = world_translation(idx)
            for prim in meshes[n["mesh"]].get("primitives", []):
                pos_acc = accessors[prim["attributes"]["POSITION"]]
                for k in range(3):
                    g_min[k] = min(g_min[k], pos_acc["min"][k] + wt[k])
                    g_max[k] = max(g_max[k], pos_acc["max"][k] + wt[k])

    return {
        "size": size,
        "nodes": node_names,
        "node_details": {n.get("name", ""): n.get("translation", [0, 0, 0]) for n in nodes},
        "texcoord0": has_texcoord0,
        "normals": has_normals,
        "min": [round(x, 3) for x in g_min],
        "max": [round(x, 3) for x in g_max],
        "dims": [round(g_max[k] - g_min[k], 3) for k in range(3)],
    }


def verify_all_glbs():
    print("\n=== VERIFYING ALL 32 EXPORTED GLBs ===")
    assert len(ASSET_MANIFEST) == 32, f"Expected 32 assets, got {len(ASSET_MANIFEST)}"
    report = {}
    for cat, path, _, req_nodes in ASSET_MANIFEST:
        assert os.path.exists(path), f"MISSING GLB: {path}"
        info = parse_glb_info(path)
        for rn in req_nodes:
            assert rn in info["nodes"], f"Missing node '{rn}' in {path}! Found: {info['nodes']}"
        assert info["texcoord0"], f"Missing TEXCOORD_0 in {path}"
        assert info["normals"], f"Missing NORMAL in {path}"
        name = os.path.basename(path)
        report[name] = info
        print(f"  OK {name:28s} | {info['size']:7d}B | dims={info['dims']} | minY={info['min'][1]:+.3f} maxY={info['max'][1]:+.3f} | minZ={info['min'][2]:+.3f} maxZ={info['max'][2]:+.3f}")
    report_path = os.path.join(DIR_OUT_SHEETS, "glb_verification_report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"=== ALL 32 GLBs PASSED! Report: {report_path} ===\n")
    return report


# ---------------------------------------------------------------------------
# Daylight Cycles Contact Sheet Renderer (re-imports actual exported GLBs!)
# ---------------------------------------------------------------------------
def setup_cycles_studio(res_x, res_y, samples=20):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.04
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 2
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.exposure = -0.35

    # Cool airy daylight sky world (matches Layer 1 palette without blowing white highlights!)
    world = bpy.data.worlds.new("DaylightWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = hex_rgba("#A8D2F2")
    bg.inputs["Strength"].default_value = 0.65

    # Warm crisp daylight sun key from front-right-above
    sun_data = bpy.data.lights.new("SunKey", type='SUN')
    sun_data.energy = 2.05
    sun_data.color = (1.0, 0.985, 0.95)
    sun_data.angle = math.radians(8.0)
    sun_obj = bpy.data.objects.new("SunKey", sun_data)
    sun_obj.rotation_euler = Euler((math.radians(48), math.radians(12), math.radians(-145)), 'XYZ')
    scene.collection.objects.link(sun_obj)

    # Soft cool fill sun from opposite rear-left so backs & shadows read crisply
    fill_data = bpy.data.lights.new("FillLight", type='SUN')
    fill_data.energy = 0.68
    fill_data.color = (0.85, 0.93, 1.0)
    fill_data.angle = math.radians(24.0)
    fill_obj = bpy.data.objects.new("FillLight", fill_data)
    fill_obj.rotation_euler = Euler((math.radians(58), math.radians(0), math.radians(38)), 'XYZ')
    scene.collection.objects.link(fill_obj)

    return scene


def add_studio_floor(y_godot=0.0, size=180.0, hex_col="#B9CFE0"):
    mat = make_mat("StudioFloorMat", hex_col, roughness=0.90)
    mesh = bpy.data.meshes.new("StudioFloor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new("StudioFloor", mesh)
    obj.location = g2b(0.0, y_godot - 0.002, 0.0)
    bpy.context.scene.collection.objects.link(obj)
    return obj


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


def look_at_camera(cam_pos_g, target_g, lens=42.0):
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = lens
    cam_data.clip_start = 0.05
    cam_data.clip_end = 200.0
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    cam_pos = g2b(*cam_pos_g)
    tgt = g2b(*target_g)
    cam_obj.location = cam_pos
    direction = tgt - cam_pos
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def add_axis_arrow(pos_g, dir_g=(0, 0, -1), length=0.65, hex_col="#FF4D4F"):
    """Small floor arrow indicator in contact sheet so forward axis is visually obvious."""
    mat = make_mat(f"Arrow_{hex_col}", hex_col, roughness=0.35)
    mb = MeshBuilder("AxisArrow")
    d = Vector(dir_g).normalized()
    p0 = Vector(pos_g)
    p1 = p0 + d * length
    mb.tube([p0, p1], 0.028, mat, sides=10)
    right = d.cross(Vector((0, 1, 0))).normalized()
    if right.length < 0.1:
        right = Vector((1, 0, 0))
    tip = p1 + d * 0.16
    mb.tube([p1 - right * 0.085, tip], [0.026, 0.008], mat, sides=8)
    mb.tube([p1 + right * 0.085, tip], [0.026, 0.008], mat, sides=8)
    return mb.build()


def render_tile(filename, res_x, res_y, setup_fn, samples=18):
    scene = setup_cycles_studio(res_x, res_y, samples=samples)
    setup_fn()
    out_path = os.path.join(TMP_RENDER_DIR, filename)
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    return out_path


def get_bbox_godot(objs):
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    bpy.context.view_layer.update()
    for o in objs:
        if o.type == 'MESH':
            for corner in o.bound_box:
                wc = o.matrix_world @ Vector(corner)
                gc = b2g(wc.x, wc.y, wc.z)
                for k in range(3):
                    mins[k] = min(mins[k], gc[k])
                    maxs[k] = max(maxs[k], gc[k])
    return mins, maxs


def render_contact_sheets():
    print("\n=== RENDERING DAYLIGHT CYCLES CONTACT SHEETS ===")

    # Helper to load character + optional head/back cosmetics + tint
    def spawn_zodiac(head_glb=None, back_glb=None, tint_hex=None):
        c_objs, _ = import_glb(os.path.join(DIR_CHARS, "zodiac_block_base.glb"))
        if tint_hex:
            mat = find_node(c_objs, "Torso")
            for o in c_objs:
                if o.type == 'MESH' and o.data:
                    for ms in o.data.materials:
                        if ms and ms.name.startswith("Mat_PlayerTint"):
                            bsdf = ms.node_tree.nodes.get("Principled BSDF")
                            bsdf.inputs["Base Color"].default_value = hex_rgba(tint_hex)
        if head_glb:
            h_objs, h_roots = import_glb(os.path.join(DIR_COSMETICS, head_glb))
            hs = find_node(c_objs, "HeadSlot")
            for hr in h_roots:
                hr.parent = hs
                hr.location = (0, 0, 0)
        if back_glb:
            b_objs, b_roots = import_glb(os.path.join(DIR_COSMETICS, back_glb))
            bs = find_node(c_objs, "BackSlot")
            for br in b_roots:
                br.parent = bs
                br.location = (0, 0, 0)
        return c_objs

    char_tiles = []
    # Top row: 3 big inspection shots of base character
    def s_base_front():
        add_studio_floor(0.0)
        spawn_zodiac()
        add_axis_arrow((0, 0.02, -0.55), (0, 0, -1), 0.45, "#FF4D4F")
        look_at_camera((-1.15, 1.05, -2.55), (0.0, 0.65, 0.0), lens=45)

    def s_base_back_key():
        add_studio_floor(0.0)
        spawn_zodiac(back_glb="back_windup_key.glb", tint_hex="#58D68D")
        add_axis_arrow((0, 0.02, 0.55), (0, 0, 1), 0.40, "#12B8D6")
        look_at_camera((1.25, 0.92, 2.35), (0.0, 0.62, 0.08), lens=45)

    def s_base_closeup():
        add_studio_floor(0.0)
        spawn_zodiac(tint_hex="#FF8C5A")
        look_at_camera((0.85, 0.95, -1.78), (0.0, 0.72, -0.05), lens=50)

    char_tiles.append(("BASE FRONT 3/4  (red arrow = Godot -Z fwd)", render_tile("c_front.png", 640, 520, s_base_front, 20)))
    char_tiles.append(("BASE BACK + back_windup_key.glb  (blue = +Z)", render_tile("c_back.png", 640, 520, s_base_back_key, 20)))
    char_tiles.append(("BASE CLOSE-UP  (no stud / mitten hands)", render_tile("c_close.png", 640, 520, s_base_closeup, 20)))

    # 6 Zodiac combos (front-3/4 + rear peek via alternating side angles!)
    zodiacs = [
        ("dragon", "head_dragon.glb", "back_dragon_wings.glb", "#3AC79A", (-1.15, 1.25, -2.75), "DRAGON (front 3/4)"),
        ("tiger", "head_tiger.glb", "back_tiger_tail.glb", "#FF9A3C", (1.28, 1.15, -2.55), "TIGER (front 3/4)"),
        ("rabbit", "head_rabbit.glb", "back_rabbit_tail.glb", "#FF9AB3", (-1.15, 1.32, -2.85), "RABBIT (front 3/4)"),
        ("ox", "head_ox.glb", "back_ox_tail.glb", "#63C0F5", (1.28, 1.25, -2.75), "OX (front 3/4)"),
        ("rooster", "head_rooster.glb", "back_rooster_wings.glb", "#FF6B6B", (-1.22, 1.22, -2.65), "ROOSTER (front 3/4)"),
        ("pig", "head_pig.glb", "back_pig_tail.glb", "#BE9DF5", (1.25, 1.20, -2.65), "PIG (front 3/4)"),
    ]
    for zkey, h_glb, b_glb, tint, cam_p, label in zodiacs:
        def make_fn(hg=h_glb, bg=b_glb, tc=tint, cp=cam_p):
            def _s():
                add_studio_floor(0.0)
                spawn_zodiac(head_glb=hg, back_glb=bg, tint_hex=tc)
                look_at_camera(cp, (0.0, 0.78, 0.0), lens=44)
            return _s
        char_tiles.append((label, render_tile(f"z_{zkey}.png", 480, 420, make_fn(), 18)))

    # Also render 6 rear-side thumbnails showing all 6 tails/wings clearly!
    back_specs = [
        ("dragon_b", "head_dragon.glb", "back_dragon_wings.glb", "#3AC79A", (1.35, 0.96, 2.25), "back_dragon_wings"),
        ("tiger_b", "head_tiger.glb", "back_tiger_tail.glb", "#FF9A3C", (-1.30, 0.86, 2.20), "back_tiger_tail"),
        ("rabbit_b", "head_rabbit.glb", "back_rabbit_tail.glb", "#FF9AB3", (1.20, 0.88, 2.15), "back_rabbit_tail"),
        ("ox_b", "head_ox.glb", "back_ox_tail.glb", "#63C0F5", (-1.25, 0.86, 2.20), "back_ox_tail"),
        ("rooster_b", "head_rooster.glb", "back_rooster_wings.glb", "#FF6B6B", (1.30, 0.90, 2.20), "back_rooster_wings"),
        ("pig_b", "head_pig.glb", "back_pig_tail.glb", "#BE9DF5", (-1.18, 0.86, 2.10), "back_pig_tail"),
    ]
    for zkey, h_glb, b_glb, tint, cam_p, label in back_specs:
        def make_bfn(hg=h_glb, bg=b_glb, tc=tint, cp=cam_p):
            def _s():
                add_studio_floor(0.0)
                spawn_zodiac(head_glb=hg, back_glb=bg, tint_hex=tc)
                look_at_camera(cp, (0.0, 0.58, 0.14), lens=46)
            return _s
        char_tiles.append((label, render_tile(f"zb_{zkey}.png", 480, 360, make_bfn(), 16)))

    # Stitch chars_zodiac_sheet.png via external Python PIL (clean typography!)
    chars_manifest = {
        "output": os.path.join(DIR_OUT_SHEETS, "chars_zodiac_sheet.png"),
        "title": "Trap Toy Dash  |  Character Base + 6 Zodiac Headgear + 7 Back Accessories (Exported GLBs)",
        "rows": [
            char_tiles[0:3],
            char_tiles[3:9],
            char_tiles[9:15],
        ],
    }

    # --- Course (12) + Traps (6) = 18 tiles in 3 rows of 6 ---
    course_items = [
        (DIR_COURSE, "tile_floor_2x2.glb", "tile_floor_2x2 (top Y=0)", (-2.8, 2.2, -2.9), (0, -0.22, 0), -0.46),
        (DIR_COURSE, "rail_guard_2m.glb", "rail_guard_2m (2m x 0.85m)", (-1.9, 1.25, -2.9), (0, 0.42, 0), 0.0),
        (DIR_COURSE, "wall_trap_panel_2x2.glb", "wall_trap_panel (+Z front)", (-1.9, 1.45, 3.2), (0, 1.0, 0), 0.0),
        (DIR_COURSE, "overhead_beam_arch.glb", "overhead_beam_arch (10m)", (-6.5, 4.4, -12.0), (0, 2.7, 0), 0.0),
        (DIR_COURSE, "obs_sweeper_bar.glb", "obs_sweeper_bar (6.4m)", (-4.4, 3.4, -6.4), (0, 0.55, 0), 0.0),
        (DIR_COURSE, "obs_seesaw_plank.glb", "obs_seesaw_plank (7.5m)", (-6.2, 2.35, -7.8), (0, 0.58, 0), 0.0),
        (DIR_COURSE, "obs_bumper_pillar.glb", "obs_bumper_pillar (1.8m)", (-2.2, 1.85, -3.2), (0, 0.88, 0), 0.0),
        (DIR_COURSE, "obs_pusher_gate.glb", "obs_pusher_gate (3.8m)", (-3.4, 2.0, -4.8), (0, 1.08, 0), 0.0),
        (DIR_COURSE, "checkpoint_arch.glb", "checkpoint_arch (10m)", (-6.4, 4.2, -12.0), (0, 2.7, 0), 0.0),
        (DIR_COURSE, "finish_crown_arch.glb", "finish_crown_arch (Crown)", (-6.8, 4.8, -13.2), (0, 3.4, 0), 0.0),
        (DIR_COURSE, "bg_cloud.glb", "bg_cloud (~5m)", (-4.2, 1.8, -6.8), (0, 0.25, 0), -1.6),
        (DIR_COURSE, "bg_floating_island.glb", "bg_floating_island", (-6.2, 3.4, -9.2), (0, 0.25, 0), -3.0),
    ]
    trap_items = [
        (DIR_TRAPS, "trap_spring_flipper.glb", "trap_spring_flipper (-Z)", (-1.8, 1.9, -2.6), (0, 0.15, 0), 0.0, (-0.55, 0.03, -1.05), (0, 0, -1), "#FF4D4F"),
        (DIR_TRAPS, "trap_ice_slip.glb", "trap_ice_slip (-Z)", (-1.8, 1.95, -2.5), (0, 0.08, 0), 0.0, (-0.55, 0.03, -1.05), (0, 0, -1), "#FF4D4F"),
        (DIR_TRAPS, "trap_turbo_boost.glb", "trap_turbo_boost (-Z)", (-1.8, 1.95, -2.5), (0, 0.08, 0), 0.0, (-0.55, 0.03, -1.05), (0, 0, -1), "#FF4D4F"),
        (DIR_TRAPS, "trap_boxing_wall.glb", "trap_boxing_wall (+Z)", (-2.6, 1.45, 3.2), (0, 0.0, 0.55), -1.4, (0, -0.95, 0.08), (0, 0, 1), "#12B8D6"),
        (DIR_TRAPS, "trap_wind_turbine.glb", "trap_wind_turbine (+Z)", (-2.6, 1.45, 3.0), (0, 0.0, 0.25), -1.4, (0, -0.95, 0.08), (0, 0, 1), "#12B8D6"),
        (DIR_TRAPS, "trap_pendulum_mallet.glb", "trap_pendulum_mallet (X sw)", (-4.4, -1.1, -5.2), (0, -1.75, 0), -4.0, None, None, None),
    ]

    ct_tiles = []
    for folder, fname, label, cam_p, tgt, fl_y in course_items:
        def make_cfn(fp=os.path.join(folder, fname), cp=cam_p, tg=tgt, fy=fl_y):
            def _s():
                add_studio_floor(fy)
                import_glb(fp)
                look_at_camera(cp, tg, lens=40)
            return _s
        ct_tiles.append((label, render_tile(f"ct_{fname}.png", 440, 360, make_cfn(), 16)))

    for folder, fname, label, cam_p, tgt, fl_y, arr_p, arr_d, arr_c in trap_items:
        def make_tfn(fp=os.path.join(folder, fname), cp=cam_p, tg=tgt, fy=fl_y, ap=arr_p, ad=arr_d, ac=arr_c):
            def _s():
                add_studio_floor(fy)
                import_glb(fp)
                if ap is not None:
                    add_axis_arrow(ap, ad, 0.55, ac)
                look_at_camera(cp, tg, lens=40)
            return _s
        ct_tiles.append((label, render_tile(f"ct_{fname}.png", 440, 360, make_tfn(), 18)))

    course_manifest = {
        "output": os.path.join(DIR_OUT_SHEETS, "course_traps_sheet.png"),
        "title": "Trap Toy Dash  |  12 Course 1 Modular Assets + 6 Surface-Snap Traps (Exported GLBs)",
        "rows": [
            ct_tiles[0:6],
            ct_tiles[6:12],
            ct_tiles[12:18],
        ],
    }

    manifest_path = os.path.join(TMP_RENDER_DIR, "sheets_manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump([chars_manifest, course_manifest], f, indent=2)

    stitch_code = f"""
import json, os
from PIL import Image, ImageDraw, ImageFont

with open({manifest_path!r}, 'r', encoding='utf-8') as f:
    sheets = json.load(f)

font_candidates = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',
]
font_path = next((p for p in font_candidates if os.path.exists(p)), None)
f_title = ImageFont.truetype(font_path, 28) if font_path else ImageFont.load_default()
f_label = ImageFont.truetype(font_path, 15) if font_path else ImageFont.load_default()

for sh in sheets:
    rows = sh['rows']
    pad = 16
    header_h = 62
    label_h = 30
    row_widths = [sum(Image.open(p).width for _, p in r) + pad * (len(r) + 1) for r in rows]
    canvas_w = max(row_widths)
    row_heights = [max(Image.open(p).height for _, p in r) + label_h for r in rows]
    canvas_h = header_h + sum(row_heights) + pad * (len(rows) + 1)

    canvas = Image.new('RGB', (canvas_w, canvas_h), (235, 244, 251))
    draw = ImageDraw.Draw(canvas)
    draw.rectangle([0, 0, canvas_w, header_h], fill=(58, 78, 108))
    draw.text((pad, 15), sh['title'], fill=(255, 255, 255), font=f_title)

    y = header_h + pad
    for r, rw, rh in zip(rows, row_widths, row_heights):
        n = len(r)
        cell_w = (canvas_w - pad * (n + 1)) // n
        img_h = rh - label_h
        x = pad
        for label, img_path in r:
            im = Image.open(img_path).convert('RGB')
            im_ratio = im.width / im.height
            fit_w = cell_w
            fit_h = int(fit_w / im_ratio)
            if fit_h > img_h:
                fit_h = img_h
                fit_w = int(fit_h * im_ratio)
            im_r = im.resize((fit_w, fit_h), Image.Resampling.LANCZOS)
            draw.rounded_rectangle([x, y, x + cell_w, y + rh], radius=10, fill=(255, 255, 255), outline=(195, 210, 221), width=2)
            ox = x + (cell_w - fit_w) // 2
            oy = y + (img_h - fit_h) // 2
            canvas.paste(im_r, (ox, oy))
            draw.rectangle([x + 2, y + img_h, x + cell_w - 2, y + rh - 2], fill=(247, 245, 238))
            draw.text((x + 10, y + img_h + 6), label, fill=(24, 43, 73), font=f_label)
            x += cell_w + pad
        y += rh + pad

    canvas.save(sh['output'], 'PNG')
    print('[SHEET SAVED]', sh['output'], canvas.size)
"""
    subprocess.run(["python3", "-c", stitch_code], check=True)


def main():
    m = reset_scene()
    print(f"=== GENERATING {len(ASSET_MANIFEST)} TRAP TOY DASH GLB ASSETS ===")
    for cat, path, fn, _ in ASSET_MANIFEST:
        m = reset_scene()
        fn(m)

    verify_all_glbs()
    render_contact_sheets()
    print("=== COMPLETE ===")


if __name__ == "__main__":
    main()
