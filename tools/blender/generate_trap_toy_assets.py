"""
generate_trap_toy_assets.py (v2 Sculptural Soft-Vinyl Edition)
Procedural Blender 4.0.2 asset generator for 《機關玩具跑 / Trap Toy Dash》.

Generates 35 commercial-quality daylight vinyl-toy .glb assets with baked
Cycles vertex Ambient Occlusion (COLOR_0), 3 seamless 512x512 pillow-cushion
tile textures, sculpted 3D Cycles logo + 16 transparent glossy 3D UI icons,
and two verification contact sheets:
  - tools/blender/v2_assets_sheet.png
  - tools/blender/v2_ui_icons_sheet.png

Run full pipeline:
  /usr/bin/blender --background --python /home/antigravity/trap-toy-dash/tools/blender/generate_trap_toy_assets.py
"""

import json
import math
import os
import struct
import subprocess
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

REPO_ROOT = "/home/antigravity/trap-toy-dash"
DIR_CHARS = os.path.join(REPO_ROOT, "assets/models/characters")
DIR_COSMETICS = os.path.join(REPO_ROOT, "assets/models/characters/cosmetics")
DIR_COURSE = os.path.join(REPO_ROOT, "assets/models/course")
DIR_TRAPS = os.path.join(REPO_ROOT, "assets/models/traps")
DIR_TEXTURES = os.path.join(REPO_ROOT, "assets/textures")
DIR_UI = os.path.join(REPO_ROOT, "assets/ui")
DIR_UI_ICONS = os.path.join(REPO_ROOT, "assets/ui/icons")
DIR_OUT_SHEETS = os.path.join(REPO_ROOT, "tools/blender")
TMP_RENDER_DIR = os.path.join(DIR_OUT_SHEETS, "_tmp_renders")
FONT_PATH_HEAVY = os.path.join(REPO_ROOT, "assets/fonts/GenSenRounded2TW-H.otf")

for d in (DIR_CHARS, DIR_COSMETICS, DIR_COURSE, DIR_TRAPS, DIR_TEXTURES,
          DIR_UI, DIR_UI_ICONS, TMP_RENDER_DIR):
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


def make_mat(name, hex_color, roughness=0.35, metallic=0.0, alpha=1.0,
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


def make_textured_tile_mat(name, albedo_path, normal_path, roughness=0.64, coat=0.16, coat_rough=0.22):
    if name in bpy.data.materials:
        mat = bpy.data.materials[name]
    else:
        mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Coat Roughness"].default_value = coat_rough

    if os.path.exists(albedo_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(albedo_path, check_existing=True)
        tex.image.colorspace_settings.name = 'sRGB'
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = hex_rgba("#F4F1E8")

    if os.path.exists(normal_path):
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = bpy.data.images.load(normal_path, check_existing=True)
        ntex.image.colorspace_settings.name = 'Non-Color'
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.85
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def init_materials():
    m = {}
    # Track & Architecture (Daylight vinyl-toy palette)
    m["ivory"] = make_mat("Mat_TrackIvory", "#F4F1E8", roughness=0.62, coat=0.16, coat_rough=0.22)
    m["sky_slate"] = make_mat("Mat_SkySlate", "#D5E4F0", roughness=0.58, coat=0.16, coat_rough=0.22)
    m["groove"] = make_mat("Mat_GrooveSlate", "#B8CAD8", roughness=0.72)
    m["navy"] = make_mat("Mat_SafetyNavy", "#2C4263", roughness=0.28, coat=0.45, coat_rough=0.12)
    m["navy_dark"] = make_mat("Mat_NavyDark", "#182B49", roughness=0.24, coat=0.52, coat_rough=0.10)
    m["white"] = make_mat("Mat_ToyWhite", "#FFFFFF", roughness=0.26, coat=0.50, coat_rough=0.10)
    m["cream"] = make_mat("Mat_SoftCream", "#FFF6E5", roughness=0.30, coat=0.38, coat_rough=0.14)
    m["socket_cyan"] = make_mat("Mat_SocketCyanGray", "#CFE8F2", roughness=0.42, coat=0.28, coat_rough=0.16)

    # Signal Obstacles & Traps (glossy molded soft-vinyl art-toy sheen!)
    m["coral"] = make_mat("Mat_CoralRed", "#FF4D4F", roughness=0.20, coat=0.72, coat_rough=0.07)
    m["coral_pad"] = make_mat("Mat_CoralPad", "#FF6366", roughness=0.24, coat=0.58, coat_rough=0.10)
    m["tangerine"] = make_mat("Mat_KineticTangerine", "#FF922B", roughness=0.20, coat=0.68, coat_rough=0.08)
    m["cyan"] = make_mat("Mat_ElectricCyan", "#12B8D6", roughness=0.20, coat=0.68, coat_rough=0.08)
    m["cyan_glow"] = make_mat("Mat_CyanGlow", "#3CE0F8", roughness=0.16, coat=0.60,
                              emission_hex="#18CBE8", emission_strength=1.1)
    m["ice"] = make_mat("Mat_IceSky", "#4DABF7", roughness=0.08, coat=0.95, coat_rough=0.04)
    m["ice_deep"] = make_mat("Mat_IceDeep", "#2684E0", roughness=0.14, coat=0.88, coat_rough=0.05)
    m["ice_frost"] = make_mat("Mat_IceFrost", "#EBF6FF", roughness=0.26, coat=0.45, coat_rough=0.12)
    m["sun_gold"] = make_mat("Mat_SunshineGold", "#FFD43B", roughness=0.20, metallic=0.12,
                             coat=0.68, coat_rough=0.08)
    m["crown_gold"] = make_mat("Mat_CrownGold", "#FFD43B", roughness=0.16, metallic=0.84,
                               coat=0.55, coat_rough=0.06)
    m["brass"] = make_mat("Mat_AntiqueBrass", "#F0B429", roughness=0.20, metallic=0.88,
                          coat=0.35, coat_rough=0.10)
    m["chrome"] = make_mat("Mat_ChromeSilver", "#E2E9F0", roughness=0.14, metallic=0.94,
                           coat=0.35, coat_rough=0.06)
    m["steel"] = make_mat("Mat_SteelGray", "#8FA0B5", roughness=0.28, metallic=0.72,
                          coat=0.25, coat_rough=0.12)
    m["dark_pit"] = make_mat("Mat_DarkPit", "#25344B", roughness=0.55, metallic=0.15)

    # Backdrop Scenery (airy storybook pastel toy diorama!)
    m["cloud"] = make_mat("Mat_CloudWhite", "#FFFDF9", roughness=0.76, coat=0.10, coat_rough=0.35)
    m["mint_bg"] = make_mat("Mat_PastelMint", "#BFE6D0", roughness=0.62, coat=0.18, coat_rough=0.26)
    m["mint_leaf"] = make_mat("Mat_TreeMint", "#89D6AE", roughness=0.42, coat=0.34, coat_rough=0.18)
    m["mint_leaf_light"] = make_mat("Mat_TreeMintLight", "#AAE5C3", roughness=0.44, coat=0.32, coat_rough=0.18)
    m["leaf_peach"] = make_mat("Mat_TreeLemon", "#FFE29A", roughness=0.42, coat=0.36, coat_rough=0.16)
    m["wood_warm"] = make_mat("Mat_ToyWood", "#C89B73", roughness=0.56, coat=0.18, coat_rough=0.25)
    m["sky_bg"] = make_mat("Mat_SoftSky", "#A9CBE6", roughness=0.66, coat=0.14, coat_rough=0.28)
    m["sky_bg_dark"] = make_mat("Mat_SoftSkyDeep", "#84B2D4", roughness=0.70, coat=0.12, coat_rough=0.30)

    # Hot-Air Balloon & Pinwheel Tower Pastels
    m["pastel_coral"] = make_mat("Mat_PastelCoral", "#FF7F82", roughness=0.28, coat=0.52, coat_rough=0.12)
    m["pastel_yellow"] = make_mat("Mat_PastelYellow", "#FFDC69", roughness=0.28, coat=0.52, coat_rough=0.12)
    m["pastel_sky"] = make_mat("Mat_PastelSkyBlue", "#68C5F2", roughness=0.28, coat=0.52, coat_rough=0.12)
    m["pastel_mint"] = make_mat("Mat_PastelMintGloss", "#38D69D", roughness=0.24, coat=0.60, coat_rough=0.10)
    m["basket_tan"] = make_mat("Mat_BasketTan", "#DDA86E", roughness=0.58, coat=0.15, coat_rough=0.26)
    m["basket_rim"] = make_mat("Mat_BasketRim", "#B87E45", roughness=0.52, coat=0.20, coat_rough=0.22)
    m["rope"] = make_mat("Mat_RopeCream", "#E9D9B8", roughness=0.72)
    m["tower_navy"] = make_mat("Mat_TowerNavy", "#4B6991", roughness=0.30, coat=0.45, coat_rough=0.14)
    m["flame_glow"] = make_mat("Mat_BurnerFlame", "#FFC247", roughness=0.20,
                               emission_hex="#FF9E2C", emission_strength=2.2)

    # Character Base (Mat_PlayerTint kept distinct for clean per-player recoloring in Godot!)
    m["player_tint"] = make_mat("Mat_PlayerTint", "#4AC3DF", roughness=0.22, coat=0.62, coat_rough=0.08)
    m["player_seam"] = make_mat("Mat_PlayerSeam", "#2D8FA8", roughness=0.38, coat=0.25, coat_rough=0.16)
    m["eye_dark"] = make_mat("Mat_EyeDark", "#182B49", roughness=0.04, coat=1.0, coat_rough=0.02)
    m["eye_shine"] = make_mat("Mat_EyeShine", "#FFFFFF", roughness=0.06,
                              emission_hex="#FFFFFF", emission_strength=0.80)
    m["blush"] = make_mat("Mat_CheekBlush", "#FF90A3", roughness=0.52, coat=0.12)
    m["sneaker_accent"] = make_mat("Mat_SneakerAccent", "#FF5C5E", roughness=0.24, coat=0.55, coat_rough=0.10)

    # Zodiac Cosmetics
    m["dragon_mint"] = make_mat("Mat_DragonMint", "#28C794", roughness=0.22, coat=0.60, coat_rough=0.09)
    m["dragon_dark"] = make_mat("Mat_DragonDeep", "#18946D", roughness=0.28, coat=0.42, coat_rough=0.12)
    m["tiger_orange"] = make_mat("Mat_TigerOrange", "#FF8A2B", roughness=0.24, coat=0.58, coat_rough=0.09)
    m["tiger_stripe"] = make_mat("Mat_TigerNavy", "#1D2F4A", roughness=0.34, coat=0.22, coat_rough=0.18)
    m["rabbit_pink"] = make_mat("Mat_RabbitPink", "#FF85A1", roughness=0.26, coat=0.52, coat_rough=0.10)
    m["rabbit_inner"] = make_mat("Mat_RabbitCream", "#FFEFE6", roughness=0.44, coat=0.16)
    m["ox_blue"] = make_mat("Mat_OxSkyBlue", "#4DB6F5", roughness=0.24, coat=0.58, coat_rough=0.09)
    m["ox_horn"] = make_mat("Mat_OxIvoryHorn", "#FFF4E0", roughness=0.22, coat=0.62, coat_rough=0.08)
    m["rooster_red"] = make_mat("Mat_RoosterCoral", "#FF4D4F", roughness=0.22, coat=0.62, coat_rough=0.08)
    m["rooster_gold"] = make_mat("Mat_RoosterGold", "#FFC93C", roughness=0.24, coat=0.58, coat_rough=0.09)
    m["pig_lavender"] = make_mat("Mat_PigLavender", "#B592F2", roughness=0.26, coat=0.54, coat_rough=0.10)
    m["pig_pink"] = make_mat("Mat_PigBlush", "#F7B7D6", roughness=0.36, coat=0.28)
    return m


# ---------------------------------------------------------------------------
# Baked 512x512 Seamless Pillowy Cushion Tile Textures
# ---------------------------------------------------------------------------
def _smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _tileable_grain(size, seed=42, blur_passes=2):
    rng = np.random.default_rng(seed)
    n = rng.standard_normal((size, size)).astype(np.float32)
    # Periodic gentle box-blur for soft molded-vinyl micro-pebble
    for _ in range(blur_passes):
        n = (
            n
            + np.roll(n, 1, 0) + np.roll(n, -1, 0)
            + np.roll(n, 1, 1) + np.roll(n, -1, 1)
        ) * 0.2
    n /= max(float(np.std(n)), 1e-5)
    return n


def generate_tile_textures():
    """Bake 3 crisp 512x512 seamless cushion tile textures into assets/textures/."""
    size = 512
    # u, v in [-1, 1] centered at tile center (periodic edge at +-1)
    coords = (np.arange(size, dtype=np.float32) + 0.5) / size * 2.0 - 1.0
    uu, vv = np.meshgrid(coords, coords)
    ax, ay = np.abs(uu), np.abs(vv)

    # Rounded-square superellipse SDF cushion profile (smooth soft corners!)
    # Outer seam at edge ~0.955, bevel roll starts around ~0.78
    corner_r = 0.24
    qx = np.maximum(ax - (0.955 - corner_r), 0.0)
    qy = np.maximum(ay - (0.955 - corner_r), 0.0)
    sdf = np.sqrt(qx * qx + qy * qy) + np.minimum(np.maximum(ax - (0.955 - corner_r), ay - (0.955 - corner_r)), 0.0) - corner_r

    # Cushion heightfield h in [0, 1] (sdf < 0 INSIDE tile, sdf == 0 at seam edge)
    # Keep edge0 < edge1 in _smoothstep always!
    bevel_t = 1.0 - _smoothstep(-0.22, -0.015, sdf)  # 1 inside flat pillow, 0 at outer seam
    cushion_profile = np.sqrt(np.clip(bevel_t * (2.0 - bevel_t), 0.0, 1.0))  # smooth circular pillow arc
    center_puff = 0.048 * (1.0 - np.clip((uu * uu + vv * vv) * 0.55, 0.0, 1.0))
    seam_dip = _smoothstep(-0.048, 0.025, sdf)  # 0 inside tile, 1 in outer rounded seam groove

    # Subtle rounded corner dimples (super clean, whisper soft toy snap-grid)
    dimple = np.zeros_like(uu)
    for cx in (-0.75, 0.75):
        for cy in (-0.75, 0.75):
            d = np.sqrt((uu - cx) ** 2 + (vv - cy) ** 2)
            dimple += (1.0 - _smoothstep(0.020, 0.056, d))

    height = cushion_profile * 0.90 + center_puff - seam_dip * 0.22 - dimple * 0.055

    # Soft matte molded-vinyl micro-grain
    grain = _tileable_grain(size, seed=2026, blur_passes=2)
    grain_fine = _tileable_grain(size, seed=77, blur_passes=1)

    # Normal map (OpenGL +X right, +Y up, +Z out) via periodic central differences
    h_norm = height + grain * 0.0028 + grain_fine * 0.0012
    dh_du = (np.roll(h_norm, -1, axis=1) - np.roll(h_norm, 1, axis=1)) * 0.5
    dh_dv = -(np.roll(h_norm, -1, axis=0) - np.roll(h_norm, 1, axis=0)) * 0.5
    strength = 11.5
    nx = -dh_du * strength
    ny = -dh_dv * strength
    nz = np.ones_like(nx)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx /= nlen; ny /= nlen; nz /= nlen
    normal_rgb = np.stack([(nx * 0.5 + 0.5), (ny * 0.5 + 0.5), (nz * 0.5 + 0.5)], axis=-1)
    normal_u8 = np.clip(normal_rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)

    # Soft directional pillow AO / light kiss baked gently into albedo
    light_kiss = (-uu * 0.55 - vv * 0.65) * 0.020 * (1.0 - seam_dip)
    # Soft cushion edge shade (not harsh black/3px lines!)
    bevel_ao = 0.90 + 0.10 * cushion_profile
    dimple_shade = 1.0 - dimple * 0.048

    def save_albedo(filename, center_hex, seam_hex):
        def h2rgb(h):
            h = h.lstrip("#")
            return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=np.float32) / 255.0
        c_col = h2rgb(center_hex)
        s_col = h2rgb(seam_hex)
        # Soft blend around outer edge into sky-blue-gray seam (CENTER strictly c_col!)
        seam_mix = np.clip(seam_dip * 0.92 + (1.0 - cushion_profile) * 0.28, 0.0, 1.0)[..., None]
        col = c_col[None, None, :] * (1.0 - seam_mix) + s_col[None, None, :] * seam_mix
        col = col * bevel_ao[..., None] * dimple_shade[..., None]
        col = col + light_kiss[..., None] + grain[..., None] * 0.0042 + grain_fine[..., None] * 0.0020
        u8 = np.clip(col * 255.0 + 0.5, 0, 255).astype(np.uint8)
        out_p = os.path.join(DIR_TEXTURES, filename)
        _save_rgb_png(u8, out_p)
        print(f"[TEXTURE] {os.path.relpath(out_p, REPO_ROOT)} ({size}x{size})")

    save_albedo("tile_ivory_albedo.png", "#F4F1E8", "#B8CAD8")
    save_albedo("tile_slate_albedo.png", "#D5E4F0", "#9AB3C7")
    norm_p = os.path.join(DIR_TEXTURES, "tile_normal.png")
    _save_rgb_png(normal_u8, norm_p)
    print(f"[TEXTURE] {os.path.relpath(norm_p, REPO_ROOT)} ({size}x{size})")


def _save_rgb_png(arr_u8, out_path):
    """Save HxWx3 uint8 array cleanly using Blender image API (zero extra deps)."""
    h, w, _ = arr_u8.shape
    # Blender image buffer is bottom-to-top RGBA float
    flipped = np.flipud(arr_u8).astype(np.float32) / 255.0
    alpha = np.ones((h, w, 1), dtype=np.float32)
    rgba = np.concatenate([flipped, alpha], axis=-1).ravel()
    img = bpy.data.images.new("_tmp_save", width=w, height=h, alpha=False)
    img.colorspace_settings.name = 'Non-Color'
    img.pixels.foreach_set(rgba)
    img.filepath_raw = out_path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)


# ---------------------------------------------------------------------------
# Scene Reset & Mesh Utilities
# ---------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return init_materials()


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


def apply_tile_top_uv(mesh_obj, tile_size=2.0):
    """Map top-surface faces cleanly onto [0..1] UVs so baked pillow textures align per tile."""
    mesh = mesh_obj.data
    uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    inv = 1.0 / tile_size
    for poly in mesh.polygons:
        if poly.normal.z > 0.35:  # Blender +Z = Godot +Y top face
            for li in poly.loop_indices:
                co = mesh.vertices[mesh.loops[li].vertex_index].co
                u = max(0.0, min(1.0, co.x * inv + 0.5))
                v = max(0.0, min(1.0, co.y * inv + 0.5))
                uv_layer.data[li].uv = (u, v)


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

    def rounded_box(self, size, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
                    bevel=0.05, segments=3, bulge=0.0, smooth=True,
                    profile=0.5, scale=(1, 1, 1), clamp_overlap=True):
        sx, sy, sz = size[0], size[1], size[2]
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0)
        bmesh.ops.scale(sub, vec=(sx, sy, sz), verts=sub.verts)
        if bevel > 0.0:
            max_bev = min(sx, sy, sz) * 0.49
            eff_bev = min(bevel, max_bev)
            bmesh.ops.bevel(
                sub, geom=list(sub.edges), offset=eff_bev, segments=segments,
                profile=profile, affect='EDGES', clamp_overlap=clamp_overlap,
            )
        if bulge != 0.0:
            hx, hy, hz = max(sx * 0.5, 1e-4), max(sy * 0.5, 1e-4), max(sz * 0.5, 1e-4)
            for v in sub.verts:
                nx, ny, nz = v.co.x / hx, v.co.y / hy, v.co.z / hz
                r = math.sqrt(nx * nx + ny * ny + nz * nz)
                if r > 1e-5:
                    v.co.x = v.co.x * (1.0 - bulge) + (nx / r) * hx * bulge
                    v.co.y = v.co.y * (1.0 - bulge) + (ny / r) * hy * bulge
                    v.co.z = v.co.z * (1.0 - bulge) + (nz / r) * hz * bulge
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        scl_g = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ scl_g
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def sphere(self, radius, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
               scale=(1, 1, 1), segments=22, rings=16, smooth=True):
        sub = bmesh.new()
        bmesh.ops.create_uvsphere(sub, u_segments=segments, v_segments=rings, radius=radius)
        rot_g = Euler([math.radians(a) for a in rot_deg], 'YXZ').to_matrix().to_4x4()
        scl_g = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        xform = G2B_MAT4 @ Matrix.Translation(Vector(pos)) @ rot_g @ scl_g
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth)

    def cylinder(self, radius, depth, mat, pos=(0, 0, 0), rot_deg=(0, 0, 0),
                 r_bottom=None, segments=26, bevel=0.0, bevel_segs=3,
                 axis='Y', cap_ends=True, smooth=True):
        r1 = radius if r_bottom is None else r_bottom
        r2 = radius
        sub = bmesh.new()
        bmesh.ops.create_cone(
            sub, cap_ends=cap_ends, cap_tris=False, segments=segments,
            radius1=r1, radius2=r2, depth=depth
        )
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
              major_seg=32, minor_seg=16, axis='Y', arc_deg=360.0,
              cap_ends=False, scale=(1, 1, 1), smooth=True):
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
                ring.append(sub.verts.new((rr * ct, rr * st, minor_r * sp)))
            rings.append(ring)

        for i in range(major_seg):
            r0 = rings[i]
            r1 = rings[(i + 1) % len(rings)]
            for j in range(minor_seg):
                j1 = (j + 1) % minor_seg
                sub.faces.new((r0[j], r1[j], r1[j1], r0[j1]))

        if not full and cap_ends:
            # Smooth rounded end caps
            c0 = sum((v.co for v in rings[0]), Vector()) / len(rings[0])
            c1 = sum((v.co for v in rings[-1]), Vector()) / len(rings[-1])
            d0 = (rings[0][0].co - rings[1][0].co).normalized() if len(rings) > 1 else Vector((0, 0, 1))
            d1 = (rings[-1][0].co - rings[-2][0].co).normalized() if len(rings) > 1 else Vector((0, 0, 1))
            t0 = sub.verts.new(c0 + d0 * minor_r * 0.55)
            t1 = sub.verts.new(c1 + d1 * minor_r * 0.55)
            for j in range(minor_seg):
                j1 = (j + 1) % minor_seg
                sub.faces.new((rings[0][j1], rings[0][j], t0))
                sub.faces.new((rings[-1][j], rings[-1][j1], t1))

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

    def tube(self, points_g, radii, mat, sides=16, cap_start=True, cap_end=True,
             scale_profile=(1.0, 1.0), smooth=True):
        pts = [Vector(p) for p in points_g]
        rads = [float(radii)] * len(pts) if isinstance(radii, (int, float)) else [float(r) for r in radii]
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

    def chevron_xz(self, width, depth, thickness, height, mat, pos=(0, 0, 0),
                   dir_sign=-1.0, bevel=0.014, bevel_segs=3, smooth=False):
        hw = width * 0.5
        hd = depth * 0.5
        cx, cy, cz = pos
        tip_lead = dir_sign * hd
        wing_lead = -dir_sign * (hd - thickness)
        tip_trail = dir_sign * (hd - thickness)
        wing_trail = -dir_sign * hd
        sub = bmesh.new()

        def mk_pair(x, z):
            return sub.verts.new((cx + x, cy, cz + z)), sub.verts.new((cx + x, cy + height, cz + z))

        l_lead = mk_pair(-hw, wing_lead)
        c_lead = mk_pair(0.0, tip_lead)
        r_lead = mk_pair(hw, wing_lead)
        r_trail = mk_pair(hw, wing_trail)
        c_trail = mk_pair(0.0, tip_trail)
        l_trail = mk_pair(-hw, wing_trail)

        sub.faces.new((l_lead[1], c_lead[1], c_trail[1], l_trail[1]))
        sub.faces.new((c_lead[1], r_lead[1], r_trail[1], c_trail[1]))
        sub.faces.new((l_trail[0], c_trail[0], c_lead[0], l_lead[0]))
        sub.faces.new((c_trail[0], r_trail[0], r_lead[0], c_lead[0]))
        ring = [l_lead, c_lead, r_lead, r_trail, c_trail, l_trail]
        for i in range(len(ring)):
            a = ring[i]
            b = ring[(i + 1) % len(ring)]
            sub.faces.new((a[0], b[0], b[1], a[1]))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            eff_bev = min(bevel, height * 0.34, thickness * 0.26)
            sharp_edges = [e for e in sub.edges if len(e.link_faces) == 2 and e.calc_face_angle() > 0.1]
            if sharp_edges:
                bmesh.ops.bevel(
                    sub, geom=sharp_edges, offset=eff_bev, segments=bevel_segs,
                    profile=0.5, affect='EDGES', clamp_overlap=True
                )
        bmesh.ops.transform(sub, matrix=G2B_MAT4, verts=sub.verts)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        self._merge_sub(sub, mat, smooth=smooth)

    def _merge_sub(self, sub, mat, smooth=True):
        m_idx = self.mat_idx(mat)
        vert_map = {v: self.bm.verts.new(v.co) for v in sub.verts}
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


def collect_meshes(root):
    out = []
    stack = [root]
    while stack:
        o = stack.pop()
        if o.type == 'MESH' and o.data and len(o.data.polygons) > 0:
            out.append(o)
        stack.extend(list(o.children))
    return out


# ---------------------------------------------------------------------------
# Fast Cycles Vertex AO Baker (COLOR_0)
# ---------------------------------------------------------------------------
def _apply_ao_remap(mesh_objs, floor_val=0.48, gamma=0.78, cool_tint=True):
    """Softly lift baked Cycles AO so vinyl toys stay bright with sky-cool crevice depth."""
    protected_mats = {"Mat_EyeShine", "Mat_CyanGlow", "Mat_BurnerFlame", "Mat_EyeDark"}
    g_min, g_max = 1.0, 0.0
    for obj in mesh_objs:
        mesh = obj.data
        ca = mesh.color_attributes.get("Col")
        if ca is None or len(ca.data) == 0:
            continue
        raw = np.empty(len(ca.data) * 4, dtype=np.float32)
        ca.data.foreach_get("color", raw)
        rgba = raw.reshape(-1, 4)
        ao = np.clip(rgba[:, 0], 0.0, 1.0)
        v = floor_val + (1.0 - floor_val) * np.power(ao, gamma)
        if cool_tint:
            inv = 1.0 - v
            r = np.clip(1.0 - inv * 1.10, 0.30, 1.0)
            g = np.clip(1.0 - inv * 0.96, 0.34, 1.0)
            b = np.clip(1.0 - inv * 0.72, 0.44, 1.0)
        else:
            r = g = b = v
        out = np.stack([r, g, b, np.ones_like(v)], axis=-1)

        # Keep eye catchlights, dark glossy eyes & emissive glow faces sparkling pure!
        for poly in mesh.polygons:
            if poly.material_index < len(mesh.materials):
                mat = mesh.materials[poly.material_index]
                if mat and mat.name in protected_mats:
                    for li in poly.loop_indices:
                        out[li] = (1.0, 1.0, 1.0, 1.0)

        g_min = min(g_min, float(out[:, 0].min()))
        g_max = max(g_max, float(out[:, 0].max()))
        ca.data.foreach_set("color", out.ravel())
        mesh.update()
    return g_min, g_max


def bake_ao_to_vertex_colors(root, ao_cfg=None):
    cfg = {
        "samples": 8,
        "distance": 0.75,
        "floor_val": 0.48,
        "gamma": 0.80,
        "cool_tint": True,
        "ground_y": None,
        "back_wall_z": None,
        "isolate_names": [],
    }
    if ao_cfg:
        cfg.update(ao_cfg)

    meshes = collect_meshes(root)
    if not meshes:
        return

    # Ensure modifiers are already applied & active UV/Col exist
    for obj in meshes:
        mesh = obj.data
        while len(mesh.color_attributes) > 0:
            mesh.color_attributes.remove(mesh.color_attributes[0])
        ca = mesh.color_attributes.new(name="Col", type='BYTE_COLOR', domain='CORNER')
        mesh.color_attributes.active = ca
        mesh.color_attributes.active_color = ca

    # Setup fast Cycles CPU AO bake
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = cfg["samples"]
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 1
    if scene.world is None:
        scene.world = bpy.data.worlds.new("_AOWorld")
    scene.world.light_settings.distance = cfg["distance"]
    scene.render.bake.target = 'VERTEX_COLORS'
    scene.render.bake.use_clear = True
    scene.render.bake.use_selected_to_active = False

    # Optional temporary bounce plane (contact AO under feet/bases or behind wall traps!)
    temp_objs = []
    if cfg["ground_y"] is not None:
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=24.0)
        tm = bpy.data.meshes.new("_TmpAOGround")
        bm.to_mesh(tm); bm.free()
        to = bpy.data.objects.new("_TmpAOGround", tm)
        to.location = g2b(0.0, cfg["ground_y"] - 0.002, 0.0)
        scene.collection.objects.link(to)
        temp_objs.append(to)
    if cfg["back_wall_z"] is not None:
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=8.0)
        bmesh.ops.rotate(bm, matrix=Euler((math.radians(90), 0, 0), 'XYZ').to_matrix(), verts=bm.verts)
        tm = bpy.data.meshes.new("_TmpAOWall")
        bm.to_mesh(tm); bm.free()
        to = bpy.data.objects.new("_TmpAOWall", tm)
        to.location = g2b(0.0, 0.0, cfg["back_wall_z"] - 0.002)
        scene.collection.objects.link(to)
        temp_objs.append(to)

    bpy.context.view_layer.update()

    # Split into static group vs isolated moving parts (so moving blades/arms never leave frozen stains!)
    iso_set = set(cfg["isolate_names"])
    static_group = [o for o in meshes if o.name not in iso_set]
    iso_group = [o for o in meshes if o.name in iso_set]

    def run_bake(target_objs, hide_objs):
        if not target_objs:
            return
        saved_hide = [(o, o.hide_render) for o in hide_objs]
        for o in hide_objs:
            o.hide_render = True
        bpy.ops.object.select_all(action='DESELECT')
        for o in target_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = target_objs[0]
        bpy.ops.object.bake(type='AO')
        for o, h in saved_hide:
            o.hide_render = h

    try:
        # Static parts bake ignoring moving parts
        run_bake(static_group, iso_group)
        # Each moving part bakes pure self-AO ignoring all other objects & temp planes
        for io in iso_group:
            others = [o for o in meshes if o != io] + temp_objs
            run_bake([io], others)
    finally:
        for to in temp_objs:
            tmesh = to.data
            bpy.data.objects.remove(to, do_unlink=True)
            bpy.data.meshes.remove(tmesh)

    _apply_ao_remap(meshes, floor_val=cfg["floor_val"], gamma=cfg["gamma"], cool_tint=cfg["cool_tint"])


def export_glb(root, filepath, ao_cfg=None):
    bake_ao_to_vertex_colors(root, ao_cfg=ao_cfg)
    select_hierarchy(root)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_attributes=True,
        export_colors=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    print(f"[EXPORT] {os.path.relpath(filepath, REPO_ROOT)} ({os.path.getsize(filepath)} bytes)")


def make_beveled_text_obj(name, body, size, extrude, bevel_depth, mat, pos_g=(0, 0, 0),
                          align_x='CENTER', align_y='CENTER', rot_deg_g=(0, 0, 0),
                          bevel_res=4, font_path=FONT_PATH_HEAVY):
    """Create a Godot-space upright beveled 3D FONT mesh facing +Z."""
    fdata = bpy.data.curves.new(name=name + "_Curve", type='FONT')
    fdata.body = body
    fdata.size = size
    fdata.extrude = extrude
    fdata.bevel_depth = bevel_depth
    fdata.bevel_resolution = bevel_res
    fdata.align_x = align_x
    fdata.align_y = align_y
    if os.path.exists(font_path):
        fdata.font = bpy.data.fonts.load(font_path, check_existing=True)
    obj = bpy.data.objects.new(name + "_Tmp", fdata)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    # Upright facing Blender -Y (Godot +Z), rotated in Godot coords if needed
    base_rot = Euler((math.radians(90.0), 0.0, 0.0), 'XYZ').to_matrix().to_4x4()
    rot_g = Euler([math.radians(a) for a in rot_deg_g], 'YXZ').to_matrix().to_4x4()
    obj.matrix_world = G2B_MAT4 @ Matrix.Translation(Vector(pos_g)) @ rot_g @ G2B_MAT4.inverted() @ base_rot
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    mesh_obj = bpy.context.active_object
    mesh_obj.name = name
    for p in mesh_obj.data.polygons:
        p.use_smooth = True
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Ensure box UVs exist for glTF verification
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    apply_box_uv(bm, scale=0.8)
    bm.to_mesh(mesh_obj.data)
    bm.free()
    return mesh_obj


# ---------------------------------------------------------------------------
# A. Character Base: zodiac_block_base.glb (Seamless Chubby Scheme C!)
# ---------------------------------------------------------------------------
def build_sneaker(mb, m, side=1.0, toe_out_deg=8.0):
    rot_y = -side * toe_out_deg
    mb.rounded_box((0.178, 0.030, 0.264), m["navy_dark"], pos=(0.0, 0.015, -0.042),
                   rot_deg=(0, rot_y, 0), bevel=0.014, segments=3)
    mb.rounded_box((0.188, 0.052, 0.278), m["white"], pos=(0.0, 0.045, -0.042),
                   rot_deg=(0, rot_y, 0), bevel=0.024, segments=4, bulge=0.10)
    mb.rounded_box((0.164, 0.100, 0.228), m["white"], pos=(0.0, 0.098, -0.032),
                   rot_deg=(0, rot_y, 0), bevel=0.046, segments=4, bulge=0.18)
    mb.sphere(0.076, m["sneaker_accent"], pos=(side * 0.016, 0.088, -0.108),
              rot_deg=(0, rot_y, 0), scale=(1.06, 0.72, 0.92), segments=22, rings=14)
    mb.rounded_box((0.094, 0.062, 0.046), m["navy"], pos=(-side * 0.009, 0.110, 0.074),
                   rot_deg=(0, rot_y, 0), bevel=0.019, segments=3)
    for i, dz in enumerate((-0.052, -0.022)):
        mb.rounded_box((0.096, 0.020, 0.020), m["navy"],
                       pos=(side * (0.007 - i * 0.002), 0.144 - i * 0.004, dz),
                       rot_deg=(12, rot_y, 0), bevel=0.009, segments=3)
    mb.cylinder(0.084, 0.052, m["white"], pos=(0.0, 0.148, 0.010),
                bevel=0.018, bevel_segs=3, axis='Y', segments=24)
    mb.cylinder(0.078, 0.024, m["navy"], pos=(0.0, 0.172, 0.010),
                bevel=0.009, bevel_segs=3, axis='Y', segments=24)


def build_zodiac_block_base(m):
    root = make_empty("ZodiacBlockBase")

    # Torso: ultra-plump rounded-cube soft-vinyl body + seamless shoulder & hip cuffs!
    t_mb = MeshBuilder("Torso")
    t_mb.rounded_box((0.52, 0.42, 0.42), m["player_tint"], pos=(0.0, 0.430, 0.0),
                     bevel=0.125, segments=5, bulge=0.18)
    # Plump hip shorts cuff blending seamlessly into thighs
    t_mb.rounded_box((0.54, 0.155, 0.44), m["player_tint"], pos=(0.0, 0.285, 0.0),
                     bevel=0.068, segments=4, bulge=0.14)
    # Soft flush waist parting bead
    t_mb.rounded_box((0.515, 0.022, 0.415), m["player_seam"], pos=(0.0, 0.340, 0.0),
                     bevel=0.010, segments=3)
    # Plump soft rounded shoulder cuffs bridging torso-to-arms seamlessly (zero gap!)
    for side in (-1.0, 1.0):
        t_mb.torus(0.095, 0.028, m["player_tint"], pos=(side * 0.235, 0.525, 0.0),
                   rot_deg=(0, 0, -side * 16), axis='X', major_seg=24, minor_seg=14)
        # Soft rounded hip socket collars bridging torso-to-legs seamlessly
        t_mb.torus(0.088, 0.028, m["player_tint"], pos=(side * 0.145, 0.232, 0.006),
                   axis='Y', major_seg=24, minor_seg=14)
    # Soft plush neck collar ring + cream rim bead
    t_mb.cylinder(0.145, 0.062, m["navy"], pos=(0.0, 0.618, 0.0),
                  bevel=0.022, bevel_segs=3, axis='Y', segments=28)
    t_mb.torus(0.152, 0.024, m["player_seam"], pos=(0.0, 0.600, 0.0),
               axis='Y', major_seg=28, minor_seg=12)
    # Back socket ring for BackSlot at (0, 0.45, +0.205)
    t_mb.torus(0.060, 0.016, m["cream"], pos=(0.0, 0.45, 0.198), axis='Z',
               major_seg=24, minor_seg=12)
    t_mb.cylinder(0.050, 0.018, m["player_seam"], pos=(0.0, 0.45, 0.193), axis='Z',
                  bevel=0.006, segments=18)
    torso = t_mb.build(parent=root)

    # BellyPanel (plush cream vinyl patch on -Z front)
    bp_mb = MeshBuilder("BellyPanel")
    bp_mb.rounded_box((0.315, 0.245, 0.064), m["cream"], pos=(0.0, 0.408, -0.198),
                      bevel=0.030, segments=4, bulge=0.18)
    bp_mb.build(parent=torso)

    make_empty("BackSlot", parent=root, local_pos_g=(0.0, 0.45, 0.205))

    # Legs (pivoted at hips, soles strictly at Godot Y = 0.0!)
    for side_name, sx in (("LegL", -0.145), ("LegR", 0.145)):
        side = -1.0 if sx < 0 else 1.0
        leg_mb = MeshBuilder(side_name)
        # Upper rounded thigh plug rising cleanly inside hip collar
        leg_mb.sphere(0.095, m["player_tint"], pos=(0.0, -0.005, 0.006),
                      scale=(1.04, 0.92, 1.02), segments=22, rings=14)
        leg_mb.cylinder(0.088, 0.145, m["player_tint"], r_bottom=0.078,
                        pos=(0.0, -0.052, 0.008), bevel=0.028, bevel_segs=3,
                        axis='Y', segments=24)
        sn_mb = MeshBuilder(side_name + "_tmp")
        build_sneaker(sn_mb, m, side=side, toe_out_deg=8.0)
        bmesh.ops.transform(sn_mb.bm, matrix=Matrix.Translation(g2b(0.0, -0.25, 0.0)),
                            verts=sn_mb.bm.verts)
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

    # Arms (seamless plump arms ending in adorable spherical mitten hands — ZERO C-claws!)
    for side_name, sx in (("ArmL", -0.275), ("ArmR", 0.275)):
        side = -1.0 if sx < 0 else 1.0
        arm_mb = MeshBuilder(side_name)
        arm_mb.sphere(0.106, m["player_tint"], pos=(-side * 0.015, -0.015, 0.0),
                      scale=(1.08, 0.98, 1.04), segments=22, rings=16)
        arm_mb.tube(
            [(-side * 0.01, -0.02, 0.0), (side * 0.042, -0.105, -0.008), (side * 0.072, -0.180, -0.018)],
            [0.090, 0.084, 0.076],
            m["player_tint"], sides=22
        )
        arm_mb.torus(0.068, 0.026, m["cream"],
                     pos=(side * 0.076, -0.188, -0.020),
                     rot_deg=(6, 0, -side * 18), axis='Y', major_seg=24, minor_seg=12)
        arm_mb.sphere(0.096, m["cream"],
                      pos=(side * 0.096, -0.248, -0.030),
                      scale=(1.0, 1.04, 0.98), segments=26, rings=18)
        arm_mb.sphere(0.045, m["cream"],
                      pos=(side * 0.036, -0.240, -0.080),
                      scale=(0.90, 1.06, 0.96), segments=18, rings=14)
        arm_mb.build(parent=root, local_pos_g=(sx, 0.545, 0.0))

    # HeadPivot at neck (0, 0.62, 0)
    head_pivot = make_empty("HeadPivot", parent=root, local_pos_g=(0.0, 0.62, 0.0))

    # HeadBlock (HUGE adorable blind-box rounded-cube vinyl head — NO top stud, NO pill-bean!)
    hb_mb = MeshBuilder("HeadBlock")
    hb_mb.rounded_box((0.73, 0.62, 0.63), m["player_tint"], pos=(0.0, 0.325, 0.0),
                      bevel=0.165, segments=5, bulge=0.18)
    for side in (-1.0, 1.0):
        hb_mb.sphere(0.060, m["player_seam"], pos=(side * 0.348, 0.312, 0.02),
                     scale=(0.34, 1.0, 1.0), segments=18, rings=12)
    hb_mb.build(parent=head_pivot)

    # FacePlate (slightly proud rounded-square cream cushion facing -Z!)
    fp_mb = MeshBuilder("FacePlate")
    fp_mb.rounded_box((0.555, 0.415, 0.064), m["cream"], pos=(0.0, 0.296, -0.308),
                      bevel=0.092, segments=5, bulge=0.08)
    # Joyful wide tiny smile arc
    fp_mb.torus(0.044, 0.010, m["eye_dark"], pos=(0.0, 0.218, -0.338),
                rot_deg=(0, 0, -152), axis='Z', arc_deg=124, major_seg=18, minor_seg=10,
                cap_ends=True)
    # Cheerful little arched eyebrows (HAPPY expression — zero worried slant!)
    for sx in (-0.135, 0.135):
        fp_mb.torus(0.042, 0.0095, m["navy"], pos=(sx, 0.382, -0.334),
                    rot_deg=(0, 0, 52), axis='Z', arc_deg=76, major_seg=14, minor_seg=8,
                    cap_ends=True)
    fp_mb.build(parent=head_pivot)

    # EyeL & EyeR (ultra-glossy rounded dark eyes + crisp white twin catchlights)
    for ename, sx in (("EyeL", -0.135), ("EyeR", 0.135)):
        e_mb = MeshBuilder(ename)
        e_mb.rounded_box((0.098, 0.120, 0.052), m["eye_dark"], pos=(0.0, 0.0, 0.0),
                         bevel=0.045, segments=5, bulge=0.18)
        e_mb.sphere(0.024, m["eye_shine"], pos=(0.020, 0.026, -0.026),
                    scale=(0.95, 1.05, 0.48), segments=16, rings=12)
        e_mb.sphere(0.011, m["eye_shine"], pos=(-0.018, -0.024, -0.026),
                    scale=(1.0, 1.0, 0.45), segments=12, rings=8)
        e_mb.build(parent=head_pivot, local_pos_g=(sx, 0.312, -0.334))

    for cname, sx in (("CheekL", -0.200), ("CheekR", 0.200)):
        c_mb = MeshBuilder(cname)
        c_mb.sphere(0.046, m["blush"], pos=(0.0, 0.0, 0.0),
                    scale=(1.24, 0.72, 0.34), segments=18, rings=12)
        c_mb.build(parent=head_pivot, local_pos_g=(sx, 0.236, -0.336))

    make_empty("HeadSlot", parent=head_pivot, local_pos_g=(0.0, 0.62, 0.0))
    export_glb(root, os.path.join(DIR_CHARS, "zodiac_block_base.glb"),
               ao_cfg={"samples": 12, "distance": 0.45, "floor_val": 0.56, "gamma": 0.76, "ground_y": 0.0})


# ---------------------------------------------------------------------------
# B. 6 Zodiac Snap-On Headgear (origin (0,0,0) at HeadSlot, facing Godot -Z)
# ---------------------------------------------------------------------------
def build_head_dragon(m):
    root = make_empty("HeadDragon")
    mb = MeshBuilder("DragonHeadgear")
    mb.rounded_box((0.69, 0.165, 0.57), m["dragon_mint"], pos=(0.0, -0.042, 0.028),
                   bevel=0.082, segments=5, bulge=0.14)
    mb.rounded_box((0.63, 0.082, 0.12), m["dragon_dark"], pos=(0.0, -0.086, -0.228),
                   rot_deg=(12, 0, 0), bevel=0.040, segments=4)
    for sx, sy, sz, rad, h in ((0.0, 0.070, -0.08, 0.100, 0.13),
                               (0.0, 0.088, 0.08, 0.116, 0.15),
                               (0.0, 0.025, 0.238, 0.095, 0.125)):
        mb.sphere(rad, m["crown_gold"], pos=(sx, sy, sz), rot_deg=(-22, 0, 0),
                  scale=(0.50, h / rad, 1.06), segments=22, rings=14)
        mb.sphere(rad * 0.74, m["dragon_dark"], pos=(sx, sy - 0.045, sz + 0.015),
                  scale=(0.68, 0.60, 0.90), segments=18, rings=12)
    for side in (-1.0, 1.0):
        pts = [(side * 0.20, 0.01, -0.06), (side * 0.255, 0.14, 0.01),
               (side * 0.305, 0.26, 0.10), (side * 0.285, 0.36, 0.19), (side * 0.245, 0.41, 0.26)]
        mb.tube(pts, [0.076, 0.066, 0.052, 0.036, 0.020], m["crown_gold"], sides=20)
        mb.torus(0.076, 0.020, m["dragon_dark"], pos=(side * 0.20, 0.02, -0.055),
                 rot_deg=(-18, 0, side * 18), axis='Y', major_seg=22, minor_seg=12)
        for fy, fz, fsc in ((-0.22, -0.06, 1.0), (-0.31, 0.02, 0.80)):
            mb.sphere(0.092 * fsc, m["dragon_mint"], pos=(side * 0.388, fy, fz),
                      rot_deg=(18, -side * 24, -side * 15), scale=(0.38, 0.74, 1.48), segments=20, rings=14)
            mb.sphere(0.055 * fsc, m["crown_gold"], pos=(side * 0.408, fy, fz + 0.05),
                      rot_deg=(18, -side * 24, -side * 15), scale=(0.34, 0.56, 1.18), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_dragon.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.56})


def build_head_tiger(m):
    root = make_empty("HeadTiger")
    mb = MeshBuilder("TigerHeadgear")
    mb.rounded_box((0.69, 0.17, 0.57), m["tiger_orange"], pos=(0.0, -0.040, 0.01),
                   bevel=0.084, segments=5, bulge=0.14)
    for sy in (-0.012, -0.064, -0.114):
        w = 0.235 if abs(sy + 0.064) > 0.02 else 0.185
        mb.rounded_box((w, 0.026, 0.058), m["tiger_stripe"], pos=(0.0, sy, -0.258),
                       rot_deg=(18, 0, 0), bevel=0.012, segments=3)
    mb.rounded_box((0.036, 0.128, 0.056), m["tiger_stripe"], pos=(0.0, -0.064, -0.256),
                   rot_deg=(18, 0, 0), bevel=0.012, segments=3)
    for side in (-1.0, 1.0):
        for sy, sz in ((-0.035, -0.12), (-0.095, -0.08)):
            mb.rounded_box((0.068, 0.026, 0.135), m["tiger_stripe"],
                           pos=(side * 0.332, sy, sz), rot_deg=(0, side * 12, 0), bevel=0.010, segments=3)
        mb.sphere(0.124, m["tiger_orange"], pos=(side * 0.268, 0.105, -0.02),
                  rot_deg=(-6, 0, -side * 16), scale=(1.04, 1.04, 0.56), segments=26, rings=16)
        mb.sphere(0.076, m["cream"], pos=(side * 0.268, 0.102, -0.064),
                  rot_deg=(-6, 0, -side * 16), scale=(0.96, 0.98, 0.40), segments=20, rings=14)
        mb.rounded_box((0.098, 0.028, 0.038), m["tiger_stripe"],
                       pos=(side * 0.270, 0.182, -0.028), rot_deg=(-6, 0, -side * 16), bevel=0.012, segments=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_tiger.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.56})


def build_head_rabbit(m):
    root = make_empty("HeadRabbit")
    mb = MeshBuilder("RabbitHeadgear")
    mb.rounded_box((0.69, 0.128, 0.53), m["rabbit_pink"], pos=(0.0, -0.030, 0.0),
                   bevel=0.062, segments=5, bulge=0.12)
    for ex, ey, ez, rx, rz, eh in ((-0.195, 0.260, 0.0, -6.0, -5.0, 0.44),
                                   (0.205, 0.248, 0.02, -16.0, 12.0, 0.42)):
        mb.rounded_box((0.182, eh, 0.112), m["rabbit_pink"], pos=(ex, ey, ez),
                       rot_deg=(rx, 0, rz), bevel=0.054, segments=5, bulge=0.18)
        rot_m = Euler((math.radians(rx), 0.0, math.radians(rz)), 'YXZ').to_matrix()
        offset = rot_m @ Vector((0.0, -0.015, -0.048))
        mb.rounded_box((0.112, eh * 0.72, 0.046), m["rabbit_inner"],
                       pos=(ex + offset.x, ey + offset.y, ez + offset.z),
                       rot_deg=(rx, 0, rz), bevel=0.022, segments=4, bulge=0.14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_rabbit.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.58})


def build_head_ox(m):
    root = make_empty("HeadOx")
    mb = MeshBuilder("OxHeadgear")
    mb.rounded_box((0.70, 0.16, 0.56), m["ox_blue"], pos=(0.0, -0.038, 0.01),
                   bevel=0.078, segments=5, bulge=0.12)
    mb.sphere(0.094, m["tiger_stripe"], pos=(0.0, 0.058, -0.07),
              scale=(1.26, 0.74, 1.08), segments=22, rings=14)
    for side in (-1.0, 1.0):
        pts = [(side * 0.25, 0.0, -0.04), (side * 0.365, 0.06, -0.06),
               (side * 0.448, 0.175, -0.08), (side * 0.425, 0.295, -0.07), (side * 0.355, 0.378, -0.05)]
        mb.tube(pts, [0.080, 0.072, 0.058, 0.042, 0.024], m["ox_horn"], sides=22)
        mb.torus(0.080, 0.020, m["crown_gold"], pos=(side * 0.265, 0.01, -0.042),
                 rot_deg=(0, 0, -side * 72), axis='Y', major_seg=24, minor_seg=12)
        mb.sphere(0.100, m["ox_blue"], pos=(side * 0.400, -0.14, 0.01),
                  rot_deg=(0, -side * 10, side * 18), scale=(1.28, 0.66, 0.74), segments=22, rings=14)
        mb.sphere(0.062, m["cream"], pos=(side * 0.405, -0.145, -0.034),
                  rot_deg=(0, -side * 10, side * 18), scale=(1.16, 0.54, 0.36), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_ox.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.56})


def build_head_rooster(m):
    root = make_empty("HeadRooster")
    mb = MeshBuilder("RoosterHeadgear")
    mb.rounded_box((0.65, 0.118, 0.51), m["rooster_gold"], pos=(0.0, -0.028, 0.0),
                   bevel=0.058, segments=5, bulge=0.12)
    for lz, ly, rad, h, rx in ((-0.155, 0.168, 0.110, 0.130, -20),
                               (0.010, 0.242, 0.124, 0.172, -2),
                               (0.175, 0.158, 0.104, 0.126, 24)):
        mb.sphere(rad, m["rooster_red"], pos=(0.0, ly, lz), rot_deg=(rx, 0, 0),
                  scale=(0.64, h / rad, 1.08), segments=26, rings=16)
    mb.rounded_box((0.122, 0.140, 0.45), m["rooster_red"], pos=(0.0, 0.082, 0.01),
                   bevel=0.056, segments=4)
    for side in (-1.0, 1.0):
        mb.sphere(0.072, m["rooster_gold"], pos=(side * 0.345, -0.06, -0.02),
                  rot_deg=(0, 0, -side * 25), scale=(0.68, 1.0, 1.12), segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_rooster.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.56})


def build_head_pig(m):
    root = make_empty("HeadPig")
    mb = MeshBuilder("PigHeadgear")
    mb.rounded_box((0.69, 0.152, 0.55), m["pig_lavender"], pos=(0.0, -0.034, 0.005),
                   bevel=0.074, segments=5, bulge=0.12)
    pts = [(0.0, 0.03, 0.02), (0.02, 0.09, -0.03), (0.0, 0.155, -0.07),
           (-0.04, 0.175, -0.02), (-0.02, 0.128, 0.025)]
    mb.tube(pts, [0.052, 0.045, 0.038, 0.030, 0.022], m["pig_pink"], sides=18)
    for side in (-1.0, 1.0):
        mb.rounded_box((0.228, 0.212, 0.088), m["pig_lavender"],
                       pos=(side * 0.344, 0.048, -0.075),
                       rot_deg=(28, -side * 16, -side * 46), bevel=0.042, segments=4, bulge=0.22)
        mb.rounded_box((0.145, 0.132, 0.046), m["pig_pink"],
                       pos=(side * 0.338, 0.024, -0.114),
                       rot_deg=(28, -side * 16, -side * 46), bevel=0.022, segments=4, bulge=0.14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "head_pig.glb"),
               ao_cfg={"samples": 10, "distance": 0.42, "floor_val": 0.58})


# ---------------------------------------------------------------------------
# C. 7 Back / Tail Accessories (origin (0,0,0) at BackSlot, protruding +Z!)
# ---------------------------------------------------------------------------
def build_back_dragon_wings(m):
    root = make_empty("BackDragonWings")
    mb = MeshBuilder("DragonWings")
    mb.cylinder(0.088, 0.058, m["dragon_dark"], pos=(0.0, 0.0, 0.022),
                axis='Z', bevel=0.022, segments=24)
    for side in (-1.0, 1.0):
        bone_pts = [(side * 0.04, 0.02, 0.04), (side * 0.18, 0.145, 0.10),
                    (side * 0.345, 0.245, 0.15), (side * 0.445, 0.205, 0.18)]
        mb.tube(bone_pts, [0.050, 0.044, 0.036, 0.026], m["crown_gold"], sides=18)
        for lx, ly, lz, rw, rh, rz in ((side * 0.21, 0.08, 0.12, 0.145, 0.135, -18),
                                       (side * 0.315, 0.10, 0.15, 0.125, 0.145, -30),
                                       (side * 0.17, -0.02, 0.10, 0.115, 0.095, -6)):
            mb.sphere(1.0, m["dragon_mint"], pos=(lx, ly, lz),
                      rot_deg=(12, -side * 18, side * rz),
                      scale=(rw, rh, 0.048), segments=22, rings=14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_dragon_wings.glb"),
               ao_cfg={"samples": 8, "distance": 0.42, "floor_val": 0.56})


def build_back_tiger_tail(m):
    root = make_empty("BackTigerTail")
    mb = MeshBuilder("TigerTail")
    pts = [(0.0, 0.0, 0.0), (0.0, -0.04, 0.10), (0.0, -0.05, 0.21),
           (0.0, 0.02, 0.31), (0.0, 0.12, 0.39), (0.0, 0.20, 0.42)]
    mb.tube(pts, [0.060, 0.057, 0.054, 0.050, 0.046, 0.042], m["tiger_orange"], sides=20)
    for idx, ring_r in ((1, 0.059), (2, 0.057), (3, 0.052), (4, 0.048)):
        p = Vector(pts[idx])
        d = (Vector(pts[idx + 1]) - Vector(pts[idx - 1])).normalized()
        pitch = math.degrees(math.atan2(-d.y, d.z))
        mb.cylinder(ring_r * 1.05, 0.034, m["tiger_stripe"], pos=p,
                    rot_deg=(pitch, 0, 0), axis='Z', bevel=0.010, segments=20)
    mb.sphere(0.048, m["tiger_stripe"], pos=pts[-1], segments=20, rings=14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_tiger_tail.glb"),
               ao_cfg={"samples": 8, "distance": 0.40, "floor_val": 0.56})


def build_back_rabbit_tail(m):
    root = make_empty("BackRabbitTail")
    mb = MeshBuilder("RabbitTail")
    for px, py, pz, pr in ((0.0, 0.0, 0.125, 0.128), (-0.072, 0.042, 0.115, 0.082),
                           (0.072, 0.042, 0.115, 0.082), (-0.070, -0.048, 0.110, 0.080),
                           (0.070, -0.048, 0.110, 0.080), (0.0, 0.078, 0.105, 0.078),
                           (0.0, -0.062, 0.154, 0.076), (0.0, 0.015, 0.218, 0.086)):
        mb.sphere(pr, m["cream"], pos=(px, py, pz), segments=22, rings=14)
    mb.cylinder(0.064, 0.044, m["rabbit_pink"], pos=(0.0, 0.0, 0.02),
                axis='Z', bevel=0.016, segments=22)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_rabbit_tail.glb"),
               ao_cfg={"samples": 8, "distance": 0.35, "floor_val": 0.62})


def build_back_ox_tail(m):
    root = make_empty("BackOxTail")
    mb = MeshBuilder("OxTail")
    pts = [(0.0, 0.0, 0.0), (0.0, -0.03, 0.10), (0.0, -0.09, 0.21),
           (0.0, -0.14, 0.30), (0.0, -0.12, 0.38)]
    mb.tube(pts, [0.048, 0.042, 0.036, 0.034, 0.032], m["ox_blue"], sides=20)
    mb.torus(0.038, 0.014, m["crown_gold"], pos=(0.0, -0.125, 0.365),
             rot_deg=(-12, 0, 0), axis='Z', major_seg=20, minor_seg=10)
    mb.sphere(0.072, m["tiger_stripe"], pos=(0.0, -0.11, 0.435),
              rot_deg=(12, 0, 0), scale=(0.88, 0.88, 1.40), segments=22, rings=14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_ox_tail.glb"),
               ao_cfg={"samples": 8, "distance": 0.40, "floor_val": 0.56})


def build_back_rooster_wings(m):
    root = make_empty("BackRoosterWings")
    mb = MeshBuilder("RoosterWings")
    mb.cylinder(0.078, 0.054, m["rooster_red"], pos=(0.0, 0.0, 0.022),
                axis='Z', bevel=0.020, segments=22)
    for side in (-1.0, 1.0):
        for fx, fy, fz, rw, rh, rz, fmat in (
            (side * 0.165, 0.052, 0.095, 0.140, 0.092, 12, m["rooster_gold"]),
            (side * 0.245, 0.00, 0.135, 0.135, 0.082, -6, m["rooster_gold"]),
            (side * 0.285, -0.052, 0.175, 0.122, 0.070, -24, m["rooster_red"]),
        ):
            mb.sphere(1.0, fmat, pos=(fx, fy, fz),
                      rot_deg=(14, -side * 22, side * rz),
                      scale=(rw, rh, 0.052), segments=22, rings=14)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_rooster_wings.glb"),
               ao_cfg={"samples": 8, "distance": 0.40, "floor_val": 0.56})


def build_back_pig_tail(m):
    root = make_empty("BackPigTail")
    mb = MeshBuilder("PigTail")
    pts = []
    steps = 40
    for i in range(steps):
        t = i / (steps - 1)
        ang = t * 2.0 * math.pi * 1.45
        r = 0.075 * (1.0 - 0.35 * t)
        pts.append((math.sin(ang) * r, math.cos(ang) * r - r * 0.25 + 0.03 * t, 0.02 + t * 0.22))
    rads = [0.040 * (1.0 - 0.38 * (i / (steps - 1))) for i in range(steps)]
    mb.tube(pts, rads, m["pig_lavender"], sides=18)
    mb.sphere(0.032, m["pig_pink"], pos=pts[-1], segments=18, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_pig_tail.glb"),
               ao_cfg={"samples": 8, "distance": 0.35, "floor_val": 0.58})


def build_back_windup_key(m):
    root = make_empty("BackWindupKey")
    mb = MeshBuilder("WindupKey")
    mb.cylinder(0.082, 0.040, m["brass"], pos=(0.0, 0.0, 0.018),
                axis='Z', bevel=0.016, segments=28)
    mb.cylinder(0.042, 0.20, m["brass"], pos=(0.0, 0.0, 0.10),
                axis='Z', bevel=0.010, segments=24)
    mb.sphere(0.060, m["crown_gold"], pos=(0.0, 0.0, 0.205),
              scale=(0.88, 1.06, 0.92), segments=24, rings=16)
    for sy in (-1.0, 1.0):
        mb.torus(0.116, 0.040, m["crown_gold"], pos=(0.0, sy * 0.132, 0.215),
                 axis='Z', major_seg=34, minor_seg=18, scale=(1.14, 1.02, 1.0))
        mb.torus(0.092, 0.016, m["brass"], pos=(0.0, sy * 0.132, 0.215),
                 axis='Z', major_seg=28, minor_seg=12, scale=(1.14, 1.02, 1.0))
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COSMETICS, "back_windup_key.glb"),
               ao_cfg={"samples": 8, "distance": 0.40, "floor_val": 0.60})


# ---------------------------------------------------------------------------
# D. Modular Course Pieces + New Festive Horizon Props + Victory Podium!
# ---------------------------------------------------------------------------
def build_tile_floor_2x2(m):
    """2.0m x 0.45m x 2.0m plush pillowy cushion tile, TOP SURFACE strictly at Godot Y = 0.0."""
    root = make_empty("TileFloor2x2")
    ivory_tex_mat = make_textured_tile_mat(
        "Mat_TrackIvory",
        os.path.join(DIR_TEXTURES, "tile_ivory_albedo.png"),
        os.path.join(DIR_TEXTURES, "tile_normal.png"),
        roughness=0.62, coat=0.18, coat_rough=0.22
    )
    mb = MeshBuilder("TileFloor", uv_scale=0.5)
    # Soft pale sky-slate underside block (Y = -0.45 .. -0.11)
    mb.rounded_box((1.96, 0.34, 1.96), m["sky_slate"], pos=(0.0, -0.28, 0.0),
                   bevel=0.075, segments=4)
    # Subtle soft groove collar lip (Y = -0.14 .. -0.05)
    mb.rounded_box((1.995, 0.090, 1.995), m["groove"], pos=(0.0, -0.095, 0.0),
                   bevel=0.032, segments=3)
    # Plush deeply-beveled ivory pillow top slab ending STRICTLY at Y = 0.0 (bevel=0.09, segs=4!)
    mb.rounded_box((1.98, 0.145, 1.98), ivory_tex_mat, pos=(0.0, -0.0725, 0.0),
                   bevel=0.090, segments=4, profile=0.52)
    # Lower rounded navy skirt lip
    mb.rounded_box((1.84, 0.065, 1.84), m["navy"], pos=(0.0, -0.4175, 0.0),
                   bevel=0.024, segments=3)
    obj = mb.build(parent=root)
    # Map top surface UVs cleanly [0..1] across full 2.0m x 2.0m tile!
    apply_tile_top_uv(obj, tile_size=2.0)
    export_glb(root, os.path.join(DIR_COURSE, "tile_floor_2x2.glb"),
               ao_cfg={"samples": 8, "distance": 0.55, "floor_val": 0.72, "gamma": 0.70})


def build_rail_guard_2m(m):
    root = make_empty("RailGuard2m")
    mb = MeshBuilder("RailGuard", uv_scale=0.6)
    for px in (-0.91, 0.91):
        mb.cylinder(0.126, 0.076, m["navy_dark"], pos=(px, 0.038, 0.0),
                    axis='Y', bevel=0.024, bevel_segs=3, segments=26)
        mb.torus(0.105, 0.018, m["white"], pos=(px, 0.078, 0.0),
                 axis='Y', major_seg=24, minor_seg=10)
        mb.cylinder(0.082, 0.72, m["navy"], pos=(px, 0.43, 0.0),
                    axis='Y', bevel=0.020, segments=26)
        mb.sphere(0.096, m["white"], pos=(px, 0.772, 0.0),
                  scale=(1.0, 0.86, 1.0), segments=24, rings=14)
        mb.torus(0.084, 0.014, m["sun_gold"], pos=(px, 0.715, 0.0),
                 axis='Y', major_seg=24, minor_seg=10)
    for bar_y in (0.36, 0.66):
        for sx, smat in ((-0.62, m["white"]), (-0.21, m["navy"]), (0.21, m["white"]), (0.62, m["navy"])):
            mb.rounded_box((0.44, 0.128, 0.118), smat, pos=(sx, bar_y, 0.0),
                           bevel=0.052, segments=4, bulge=0.10)
        for ex in (-0.82, 0.82):
            mb.torus(0.068, 0.018, m["white"], pos=(ex, bar_y, 0.0),
                     axis='X', major_seg=20, minor_seg=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "rail_guard_2m.glb"),
               ao_cfg={"samples": 8, "distance": 0.60, "floor_val": 0.52, "ground_y": 0.0})


def build_wall_trap_panel_2x2(m):
    root = make_empty("WallTrapPanel2x2")
    mb = MeshBuilder("WallTrapPanel", uv_scale=0.5)
    mb.rounded_box((2.0, 2.0, 0.36), m["sky_slate"], pos=(0.0, 1.0, 0.0),
                   bevel=0.068, segments=4)
    mb.rounded_box((2.04, 0.14, 0.39), m["navy"], pos=(0.0, 0.07, 0.0),
                   bevel=0.036, segments=3)
    mb.rounded_box((2.04, 0.14, 0.39), m["navy"], pos=(0.0, 1.93, 0.0),
                   bevel=0.036, segments=3)
    mb.rounded_box((1.72, 1.68, 0.058), m["cyan"], pos=(0.0, 1.0, 0.162),
                   bevel=0.026, segments=3)
    mb.rounded_box((1.54, 1.50, 0.068), m["socket_cyan"], pos=(0.0, 1.0, 0.160),
                   bevel=0.026, segments=3)
    mb.rounded_box((0.92, 0.032, 0.028), m["groove"], pos=(0.0, 1.0, 0.184), bevel=0.010, segments=2)
    mb.rounded_box((0.032, 0.92, 0.028), m["groove"], pos=(0.0, 1.0, 0.184), bevel=0.010, segments=2)
    for rx in (-0.64, 0.64):
        for ry in (0.38, 1.62):
            mb.cylinder(0.056, 0.028, m["navy"], pos=(rx, ry, 0.184), axis='Z', bevel=0.010, segments=16)
            mb.sphere(0.044, m["chrome"], pos=(rx, ry, 0.194), scale=(1.0, 1.0, 0.52), segments=16, rings=10)
    mb.rounded_box((1.66, 1.58, 0.042), m["groove"], pos=(0.0, 1.0, -0.170), bevel=0.018, segments=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "wall_trap_panel_2x2.glb"),
               ao_cfg={"samples": 8, "distance": 0.70, "floor_val": 0.56, "ground_y": 0.0})


def build_overhead_beam_arch(m):
    root = make_empty("OverheadBeamArch")
    mb = MeshBuilder("OverheadBeam", uv_scale=0.35)
    for px in (-4.7, 4.7):
        mb.rounded_box((1.18, 0.40, 1.44), m["navy_dark"], pos=(px, 0.20, 0.0),
                       bevel=0.088, segments=4)
        mb.rounded_box((0.82, 4.46, 1.08), m["white"], pos=(px, 2.49, 0.0),
                       bevel=0.135, segments=4)
        for by, bmat in ((0.76, m["cyan"]), (1.46, m["navy"]), (3.86, m["navy"])):
            mb.rounded_box((0.92, 0.30, 1.18), bmat, pos=(px, by, 0.0),
                           bevel=0.068, segments=3)
        mb.rounded_box((1.12, 1.12, 1.34), m["navy"], pos=(px, 4.96, 0.0),
                       bevel=0.18, segments=4)
        mb.sphere(0.18, m["sun_gold"], pos=(px, 5.58, 0.0), scale=(1.0, 0.65, 1.0), segments=20, rings=12)
    mb.rounded_box((9.64, 0.88, 1.26), m["navy"], pos=(0.0, 4.94, 0.0),
                   bevel=0.145, segments=4)
    for sz in (-0.63, 0.63):
        mb.rounded_box((8.65, 0.30, 0.10), m["white"], pos=(0.0, 4.94, sz),
                       bevel=0.040, segments=3)
    mb.rounded_box((8.92, 0.18, 0.68), m["cyan"], pos=(0.0, 5.42, 0.0),
                   bevel=0.068, segments=3)
    for sx in (-3.0, 0.0, 3.0):
        mb.rounded_box((1.74, 0.072, 1.08), m["cyan"], pos=(sx, 4.50, 0.0),
                       bevel=0.026, segments=3)
        mb.rounded_box((1.54, 0.080, 0.90), m["socket_cyan"], pos=(sx, 4.496, 0.0),
                       bevel=0.022, segments=3)
        for rx in (-0.62, 0.62):
            for rz in (-0.30, 0.30):
                mb.sphere(0.042, m["chrome"], pos=(sx + rx, 4.462, rz),
                          scale=(1.0, 0.48, 1.0), segments=14, rings=8)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "overhead_beam_arch.glb"),
               ao_cfg={"samples": 8, "distance": 1.2, "floor_val": 0.50, "ground_y": 0.0})


def build_obs_sweeper_bar(m):
    root = make_empty("ObsSweeperBar")
    hub_mb = MeshBuilder("SweeperHub", uv_scale=0.55)
    hub_mb.cylinder(0.68, 0.16, m["navy"], pos=(0.0, 0.08, 0.0),
                    axis='Y', bevel=0.052, bevel_segs=3, segments=32)
    hub_mb.torus(0.58, 0.048, m["cyan"], pos=(0.0, 0.16, 0.0), axis='Y', major_seg=32, minor_seg=12)
    hub_mb.cylinder(0.48, 0.36, m["white"], pos=(0.0, 0.31, 0.0),
                    axis='Y', bevel=0.068, bevel_segs=3, segments=32)
    hub_mb.cylinder(0.30, 0.52, m["navy"], pos=(0.0, 0.62, 0.0),
                    axis='Y', bevel=0.036, segments=28)
    hub_mb.sphere(0.35, m["sun_gold"], pos=(0.0, 0.88, 0.0),
                  scale=(1.0, 0.64, 1.0), segments=28, rings=16)
    for i in range(6):
        ang = (i / 6.0) * 2.0 * math.pi
        hub_mb.sphere(0.042, m["chrome"], pos=(math.cos(ang) * 0.56, 0.165, math.sin(ang) * 0.56),
                      scale=(1.0, 0.55, 1.0), segments=12, rings=8)
    hub_mb.build(parent=root)

    arm_mb = MeshBuilder("SweeperArm", uv_scale=0.5)
    arm_mb.cylinder(0.36, 0.36, m["navy_dark"], pos=(0.0, 0.0, 0.0),
                    axis='Y', bevel=0.062, bevel_segs=3, segments=28)
    for side in (-1.0, 1.0):
        for cx, length, rad, smat in ((0.62, 0.72, 0.225, m["coral"]),
                                      (1.30, 0.68, 0.232, m["white"]),
                                      (1.98, 0.72, 0.238, m["coral"]),
                                      (2.58, 0.56, 0.244, m["white"])):
            arm_mb.cylinder(rad, length, smat, pos=(side * cx, 0.0, 0.0),
                            axis='X', bevel=0.068, bevel_segs=4, segments=28)
        arm_mb.torus(0.245, 0.038, m["sun_gold"], pos=(side * 2.74, 0.0, 0.0),
                     axis='X', major_seg=28, minor_seg=12)
        arm_mb.cylinder(0.32, 0.46, m["coral"], pos=(side * 2.95, 0.0, 0.0),
                        axis='X', bevel=0.125, bevel_segs=4, segments=32)
        arm_mb.sphere(0.18, m["white"], pos=(side * 3.13, 0.0, 0.0),
                      scale=(0.52, 1.0, 1.0), segments=22, rings=14)
    arm_mb.build(parent=root, local_pos_g=(0.0, 0.55, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "obs_sweeper_bar.glb"),
               ao_cfg={"samples": 10, "distance": 0.85, "floor_val": 0.50,
                       "ground_y": 0.0, "isolate_names": ["SweeperArm"]})


def build_obs_seesaw_plank(m):
    root = make_empty("ObsSeesawPlank")
    cr_mb = MeshBuilder("SeesawCradle", uv_scale=0.45)
    for sz in (-1.55, 1.55):
        cr_mb.rounded_box((1.42, 0.18, 0.66), m["navy_dark"], pos=(0.0, 0.09, sz),
                          bevel=0.056, segments=3)
        cr_mb.rounded_box((0.96, 0.58, 0.50), m["navy"], pos=(0.0, 0.41, sz),
                          bevel=0.095, segments=4)
        cr_mb.cylinder(0.26, 0.62, m["chrome"], pos=(0.0, 0.72, sz),
                       axis='Z', bevel=0.048, bevel_segs=3, segments=26)
        cr_mb.torus(0.22, 0.028, m["sun_gold"], pos=(0.0, 0.72, sz + (0.31 if sz > 0 else -0.31)),
                    axis='Z', major_seg=24, minor_seg=10)
    cr_mb.cylinder(0.16, 3.85, m["steel"], pos=(0.0, 0.72, 0.0),
                   axis='Z', bevel=0.028, segments=22)
    cr_mb.rounded_box((0.56, 0.15, 3.55), m["navy_dark"], pos=(0.0, 0.075, 0.0),
                      bevel=0.042, segments=3)
    cr_mb.build(parent=root)

    dk_mb = MeshBuilder("SeesawDeck", uv_scale=0.4)
    dk_mb.rounded_box((4.0, 0.38, 7.5), m["sun_gold"], pos=(0.0, 0.0, 0.0),
                      bevel=0.105, segments=4)
    dk_mb.rounded_box((0.62, 0.052, 7.18), m["white"], pos=(0.0, 0.175, 0.0),
                      bevel=0.022, segments=3)
    for sx in (-1.92, 1.92):
        dk_mb.rounded_box((0.24, 0.28, 7.22), m["coral"], pos=(sx, 0.06, 0.0),
                          bevel=0.088, segments=4)
    for sz in (-3.15, -2.55, 2.55, 3.15):
        for sx in (-1.12, 1.12):
            dk_mb.rounded_box((1.14, 0.040, 0.22), m["white"], pos=(sx, 0.178, sz),
                              bevel=0.016, segments=3)
    dk_mb.rounded_box((0.60, 0.14, 3.24), m["navy"], pos=(0.0, -0.20, 0.0),
                      bevel=0.045, segments=3)
    dk_mb.build(parent=root, local_pos_g=(0.0, 0.72, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "obs_seesaw_plank.glb"),
               ao_cfg={"samples": 8, "distance": 1.0, "floor_val": 0.52,
                       "ground_y": 0.0, "isolate_names": ["SeesawDeck"]})


def build_obs_bumper_pillar(m):
    root = make_empty("ObsBumperPillar")
    mb = MeshBuilder("BumperPillar", uv_scale=0.55)
    mb.cylinder(0.76, 0.20, m["navy"], pos=(0.0, 0.10, 0.0),
                axis='Y', bevel=0.060, bevel_segs=3, segments=36)
    for i in range(8):
        ang = (i / 8.0) * 2.0 * math.pi
        mb.sphere(0.042, m["chrome"], pos=(math.cos(ang) * 0.68, 0.195, math.sin(ang) * 0.68),
                  scale=(1.0, 0.55, 1.0), segments=12, rings=8)
    mb.cylinder(0.57, 1.38, m["navy_dark"], pos=(0.0, 0.85, 0.0),
                axis='Y', bevel=0.030, segments=32)
    for ry, maj_r, min_r, rmat in ((0.36, 0.64, 0.168, m["tangerine"]),
                                   (0.66, 0.61, 0.158, m["white"]),
                                   (0.96, 0.65, 0.168, m["tangerine"]),
                                   (1.26, 0.61, 0.158, m["white"])):
        mb.torus(maj_r - min_r * 0.22, min_r, rmat, pos=(0.0, ry, 0.0),
                 axis='Y', major_seg=38, minor_seg=18, scale=(1.0, 1.08, 1.0))
    mb.sphere(0.67, m["tangerine"], pos=(0.0, 1.44, 0.0),
              scale=(1.0, 0.545, 1.0), segments=36, rings=18)
    mb.torus(0.35, 0.052, m["white"], pos=(0.0, 1.71, 0.0),
             axis='Y', major_seg=32, minor_seg=12)
    mb.sphere(0.155, m["sun_gold"], pos=(0.0, 1.758, 0.0),
              scale=(1.0, 0.42, 1.0), segments=22, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "obs_bumper_pillar.glb"),
               ao_cfg={"samples": 10, "distance": 0.75, "floor_val": 0.50, "ground_y": 0.0})


def build_obs_pusher_gate(m):
    root = make_empty("ObsPusherGate")
    mb = MeshBuilder("PusherGate", uv_scale=0.45)
    mb.rounded_box((3.74, 0.24, 0.68), m["navy"], pos=(0.0, 0.12, 0.0),
                   bevel=0.064, segments=4)
    mb.rounded_box((3.58, 1.92, 0.64), m["cyan"], pos=(0.0, 1.16, 0.0),
                   bevel=0.145, segments=5, bulge=0.04)
    for sx in (-1.05, 0.0, 1.05):
        mb.rounded_box((0.48, 1.68, 0.70), m["coral"], pos=(sx, 1.18, 0.0),
                       bevel=0.068, segments=4)
    for side in (-1.0, 1.0):
        mb.rounded_box((0.24, 1.72, 0.74), m["white"], pos=(side * 1.78, 1.18, 0.0),
                       bevel=0.098, segments=4)
    mb.rounded_box((3.24, 0.19, 0.46), m["white"], pos=(0.0, 2.11, 0.0),
                   bevel=0.072, segments=4)
    for sx in (-1.35, 1.35):
        mb.cylinder(0.11, 0.06, m["navy"], pos=(sx, 2.13, 0.0), axis='Y', bevel=0.02, segments=18)
        mb.sphere(0.098, m["sun_gold"], pos=(sx, 2.18, 0.0), scale=(1.0, 0.72, 1.0), segments=20, rings=12)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "obs_pusher_gate.glb"),
               ao_cfg={"samples": 8, "distance": 0.90, "floor_val": 0.50, "ground_y": 0.0})


def build_checkpoint_arch(m):
    root = make_empty("CheckpointArch")
    mb = MeshBuilder("CheckpointArch", uv_scale=0.35)
    for px in (-4.7, 4.7):
        mb.cylinder(0.72, 0.32, m["navy"], pos=(px, 0.16, 0.0),
                    axis='Y', bevel=0.082, bevel_segs=3, segments=28)
        mb.torus(0.62, 0.055, m["white"], pos=(px, 0.32, 0.0), axis='Y', major_seg=28, minor_seg=12)
        for i in range(6):
            sy = 0.65 + i * 0.68
            smat = m["cyan"] if i % 2 == 0 else m["white"]
            mb.cylinder(0.48, 0.72, smat, pos=(px, sy, 0.0),
                        axis='Y', bevel=0.085, bevel_segs=4, segments=28)
        mb.sphere(0.58, m["cyan_glow"], pos=(px, 5.46, 0.0),
                  scale=(1.0, 0.94, 1.0), segments=26, rings=16)
        mb.torus(0.55, 0.095, m["white"], pos=(px, 5.05, 0.0), axis='Y', major_seg=28, minor_seg=12)
    mb.rounded_box((9.84, 0.90, 1.02), m["cyan"], pos=(0.0, 4.99, 0.0),
                   bevel=0.22, segments=5)
    for sz in (-0.50, 0.50):
        mb.rounded_box((5.65, 0.50, 0.12), m["white"], pos=(0.0, 4.99, sz),
                       bevel=0.052, segments=3)
        for cx in (-3.6, 3.6):
            mb.torus(0.20, 0.036, m["white"], pos=(cx, 4.99, sz), axis='Z', major_seg=22, minor_seg=10)
            mb.sphere(0.185, m["sun_gold"], pos=(cx, 4.99, sz),
                      scale=(1.0, 1.0, 0.48), segments=20, rings=12)
    mb.rounded_box((8.0, 0.10, 0.36), m["cyan_glow"], pos=(0.0, 4.55, 0.0), bevel=0.04, segments=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "checkpoint_arch.glb"),
               ao_cfg={"samples": 8, "distance": 1.2, "floor_val": 0.52, "ground_y": 0.0})


def build_sculpted_crown(mb, m, scale=1.0, y_offset=0.0):
    """Reusable lush royal vinyl 3D crown used on finish arch & 3D logo!"""
    s = scale
    mb.torus(0.76 * s, 0.175 * s, m["crown_gold"], pos=(0.0, -0.45 * s + y_offset, 0.0),
             axis='Y', major_seg=36, minor_seg=16)
    mb.cylinder(0.88 * s, 0.58 * s, m["crown_gold"], r_bottom=0.74 * s,
                pos=(0.0, -0.16 * s + y_offset, 0.0), axis='Y', bevel=0.055 * s, segments=36)
    mb.sphere(0.70 * s, m["coral"], pos=(0.0, -0.08 * s + y_offset, 0.0),
              scale=(1.0, 0.68, 1.0), segments=28, rings=16)
    gem_mats = [m["coral"], m["cyan"], m["white"], m["coral"], m["cyan"]]
    for i in range(5):
        ang = (i / 5.0) * 2.0 * math.pi + math.pi * 0.1
        px, pz = math.cos(ang) * 0.80 * s, math.sin(ang) * 0.80 * s
        tx, tz = math.cos(ang) * 0.98 * s, math.sin(ang) * 0.98 * s
        mb.tube([(px, 0.02 * s + y_offset, pz), (tx, 0.56 * s + y_offset, tz)],
                [0.24 * s, 0.095 * s], m["crown_gold"], sides=16)
        mb.sphere(0.16 * s, m["crown_gold"], pos=(tx, 0.64 * s + y_offset, tz), segments=20, rings=14)
        gx, gz = math.cos(ang) * 0.93 * s, math.sin(ang) * 0.93 * s
        mb.sphere(0.145 * s, gem_mats[i], pos=(gx, -0.42 * s + y_offset, gz), segments=18, rings=12)


def build_finish_crown_arch(m):
    root = make_empty("FinishCrownArch")
    mb = MeshBuilder("FinishArch", uv_scale=0.35)
    for px in (-4.7, 4.7):
        mb.rounded_box((1.28, 0.36, 1.44), m["navy"], pos=(px, 0.18, 0.0), bevel=0.09, segments=4)
        for i in range(6):
            sy = 0.70 + i * 0.68
            smat = m["coral"] if i % 2 == 0 else m["white"]
            mb.cylinder(0.50, 0.72, smat, pos=(px, sy, 0.0),
                        axis='Y', bevel=0.085, bevel_segs=4, segments=28)
        mb.cylinder(0.58, 0.26, m["navy"], pos=(px, 4.98, 0.0), axis='Y', bevel=0.06, segments=28)
        mb.sphere(0.45, m["crown_gold"], pos=(px, 5.46, 0.0), segments=26, rings=16)
    mb.rounded_box((9.88, 1.06, 1.10), m["navy"], pos=(0.0, 5.05, 0.0), bevel=0.18, segments=4)
    cols, rows = 10, 2
    cw, ch = 8.4 / cols, 0.38
    for sz in (-0.545, 0.545):
        for r in range(rows):
            for c in range(cols):
                cx = -4.2 + (c + 0.5) * cw
                cy = 4.86 + r * ch
                tile_mat = m["coral"] if (r + c) % 2 == 0 else m["white"]
                mb.rounded_box((cw * 0.96, ch * 0.94, 0.11), tile_mat,
                               pos=(cx, cy, sz), bevel=0.030, segments=3)
    mb.cylinder(0.88, 0.28, m["coral"], pos=(0.0, 5.64, 0.0), axis='Y', bevel=0.068, segments=32)
    mb.cylinder(0.65, 0.18, m["crown_gold"], pos=(0.0, 5.82, 0.0), axis='Y', bevel=0.048, segments=32)
    mb.build(parent=root)

    cr = MeshBuilder("CrownMesh", uv_scale=0.55)
    build_sculpted_crown(cr, m, scale=1.0, y_offset=0.0)
    cr.build(parent=root, local_pos_g=(0.0, 6.60, 0.0))
    export_glb(root, os.path.join(DIR_COURSE, "finish_crown_arch.glb"),
               ao_cfg={"samples": 8, "distance": 1.2, "floor_val": 0.52,
                       "ground_y": 0.0, "isolate_names": ["CrownMesh"]})


def build_bg_cloud(m):
    """Smooth marshmallow toy cloud via VOXEL REMESH (0.14) + SMOOTH (0.65 x 10) — ZERO seams!"""
    root = make_empty("BgCloud")
    mb = MeshBuilder("BgCloud", uv_scale=0.25)
    lobes = [
        (0.0, 0.36, 0.0, 1.32, 1.02, 1.04),
        (-1.22, 0.12, 0.12, 1.00, 0.86, 0.90),
        (1.24, 0.18, -0.08, 1.06, 0.90, 0.94),
        (-2.06, -0.16, -0.04, 0.72, 0.66, 0.72),
        (2.10, -0.14, 0.10, 0.76, 0.68, 0.74),
        (-0.56, 0.78, -0.16, 0.84, 0.72, 0.78),
        (0.64, 0.72, 0.20, 0.78, 0.68, 0.74),
    ]
    for lx, ly, lz, sx, sy, sz in lobes:
        mb.sphere(1.0, m["cloud"], pos=(lx, ly, lz), scale=(sx, sy, sz), segments=20, rings=14)
    mb.rounded_box((4.25, 0.78, 1.56), m["cloud"], pos=(0.0, -0.34, 0.0), bevel=0.38, segments=4)
    cloud_obj = mb.build(parent=root)

    # Apply VOXEL remesh + Laplacian smooth so ALL intersecting seams dissolve into marshmallow silk!
    bpy.ops.object.select_all(action='DESELECT')
    cloud_obj.select_set(True)
    bpy.context.view_layer.objects.active = cloud_obj
    rem = cloud_obj.modifiers.new(name="VoxelRemesh", type='REMESH')
    rem.mode = 'VOXEL'
    rem.voxel_size = 0.14
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)

    sm = cloud_obj.modifiers.new(name="MarshmallowSmooth", type='SMOOTH')
    sm.factor = 0.65
    sm.iterations = 10
    bpy.ops.object.modifier_apply(modifier=sm.name)

    for p in cloud_obj.data.polygons:
        p.use_smooth = True
    # Reassign UV + cloud material cleanly (remesh preserves mat 0, rebuild UV)
    bm = bmesh.new()
    bm.from_mesh(cloud_obj.data)
    apply_box_uv(bm, scale=0.25)
    bm.to_mesh(cloud_obj.data)
    bm.free()
    cloud_obj.data.materials.clear()
    cloud_obj.data.materials.append(m["cloud"])

    export_glb(root, os.path.join(DIR_COURSE, "bg_cloud.glb"),
               ao_cfg={"samples": 8, "distance": 2.4, "floor_val": 0.66, "gamma": 1.35, "ground_y": -1.35})


def build_bg_floating_island(m):
    """Upgraded pastel toy floating island with pillowy mint turf + cute tiny toy trees!"""
    root = make_empty("BgFloatingIsland")
    mb = MeshBuilder("BgFloatingIsland", uv_scale=0.28)
    # Smoothly rounded tapered sky-blue underside block tiers
    for tx, ty, tz, w, h, d, bev, tmat in (
        (0.0, -2.05, 0.0, 2.0, 1.05, 1.75, 0.42, m["sky_bg_dark"]),
        (0.0, -1.00, 0.0, 3.7, 1.35, 3.1, 0.48, m["sky_bg"]),
        (0.0, 0.22, 0.0, 5.2, 1.48, 4.35, 0.50, m["sky_bg"]),
    ):
        mb.rounded_box((w, h, d), tmat, pos=(tx, ty, tz), bevel=bev, segments=5, bulge=0.10)
    # Bottom cute hanging mini-stone nub
    mb.sphere(0.68, m["sky_bg_dark"], pos=(0.45, -2.55, 0.25), scale=(1.0, 0.72, 0.92), segments=18, rings=12)

    # Thick plush pillowy mint turf cap + soft cream lip trim
    mb.rounded_box((5.65, 0.34, 4.72), m["cream"], pos=(0.0, 0.92, 0.0), bevel=0.16, segments=4)
    mb.rounded_box((6.25, 1.24, 5.25), m["mint_bg"], pos=(0.0, 1.46, 0.0),
                   bevel=0.52, segments=5, bulge=0.10)
    # Soft rolling toy hills
    mb.sphere(1.38, m["mint_bg"], pos=(-1.25, 2.02, -0.45), scale=(1.18, 0.62, 1.08), segments=24, rings=14)
    mb.sphere(1.05, m["mint_bg"], pos=(1.42, 1.98, 0.58), scale=(1.08, 0.60, 1.12), segments=22, rings=14)

    # 3 adorable miniature toy trees (2 lollipop spheres + 1 rounded-cube bush tree!)
    # Tree 1 (tall lollipop mint)
    mb.cylinder(0.18, 1.25, m["wood_warm"], r_bottom=0.22, pos=(-1.45, 2.95, -0.50),
                bevel=0.05, segments=18)
    mb.sphere(0.95, m["mint_leaf"], pos=(-1.45, 3.85, -0.50), scale=(1.0, 0.94, 1.0), segments=26, rings=16)
    mb.sphere(0.55, m["mint_leaf_light"], pos=(-1.85, 3.60, -0.15), segments=20, rings=12)
    # Tree 2 (cute shorter rounded-cube pastel tree)
    mb.cylinder(0.15, 0.95, m["wood_warm"], r_bottom=0.19, pos=(1.55, 2.82, 0.58),
                bevel=0.045, segments=16)
    mb.rounded_box((1.22, 1.15, 1.22), m["mint_leaf_light"], pos=(1.55, 3.56, 0.58),
                   bevel=0.38, segments=5, bulge=0.16)
    # Tree 3 (tiny warm-lemon lollipop accent tree!)
    mb.cylinder(0.12, 0.78, m["wood_warm"], r_bottom=0.15, pos=(0.55, 2.52, -1.25),
                bevel=0.04, segments=16)
    mb.sphere(0.68, m["leaf_peach"], pos=(0.55, 3.12, -1.25), scale=(1.02, 0.90, 1.0), segments=22, rings=14)

    # Tiny smooth cream toy pebbles & mini tuft bushes
    mb.sphere(0.45, m["cloud"], pos=(0.30, 2.22, 1.18), scale=(1.2, 0.65, 1.0), segments=18, rings=12)
    mb.sphere(0.32, m["mint_leaf"], pos=(-0.45, 2.20, -1.55), scale=(1.1, 0.72, 1.0), segments=16, rings=10)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "bg_floating_island.glb"),
               ao_cfg={"samples": 8, "distance": 1.4, "floor_val": 0.58, "gamma": 0.78})


def build_bg_hot_air_balloon(m):
    """NEW: Cheerful vertical-striped pastel hot-air balloon (~4.8m wide x 7.2m tall, base Y=0)."""
    root = make_empty("BgHotAirBalloon")
    mb = MeshBuilder("HotAirBalloon", uv_scale=0.30)

    # Sculpted curved teardrop balloon envelope with 12 softly puffed alternating pastel gores!
    stripe_mats = [m["pastel_coral"], m["cream"], m["pastel_yellow"], m["pastel_sky"]]
    n_gores = 12
    segs_per_gore = 4
    total_u = n_gores * segs_per_gore
    rings_v = 26
    # Profile height from Y=2.45 (mouth) to Y=7.10 (crown top), max radius 2.38m -> 4.76m wide!
    profile_pts = [
        (0.00, 0.52), (0.06, 0.70), (0.14, 0.98), (0.24, 1.38),
        (0.36, 1.82), (0.48, 2.18), (0.60, 2.36), (0.72, 2.34),
        (0.82, 2.12), (0.90, 1.68), (0.96, 1.02), (0.99, 0.42), (1.00, 0.04)
    ]

    def interp_radius(t):
        for i in range(len(profile_pts) - 1):
            t0, r0 = profile_pts[i]
            t1, r1 = profile_pts[i + 1]
            if t0 <= t <= t1:
                u = (t - t0) / max(t1 - t0, 1e-6)
                u = u * u * (3.0 - 2.0 * u)
                return r0 * (1.0 - u) + r1 * u
        return 0.04

    y0, y1 = 2.45, 7.08
    # Build gore-by-gore with separate material per gore so stripes are razor crisp!
    for g in range(n_gores):
        gmat = stripe_mats[g % len(stripe_mats)]
        sub = bmesh.new()
        grid = []
        for iv in range(rings_v + 1):
            tv = iv / rings_v
            yg = y0 + tv * (y1 - y0)
            base_r = interp_radius(tv)
            row = []
            for iu in range(segs_per_gore + 1):
                local_t = iu / segs_per_gore
                # Gentle scalloped puff outward in middle of each gore (vinyl balloon feel!)
                puff = 1.0 + 0.045 * math.sin(local_t * math.pi) * math.sin(tv * math.pi)
                ang = ((g + local_t) / n_gores) * 2.0 * math.pi
                rr = base_r * puff
                row.append(sub.verts.new(g2b(math.cos(ang) * rr, yg, math.sin(ang) * rr)))
            grid.append(row)
        for iv in range(rings_v):
            for iu in range(segs_per_gore):
                sub.faces.new((grid[iv][iu], grid[iv][iu + 1], grid[iv + 1][iu + 1], grid[iv + 1][iu]))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        mb._merge_sub(sub, gmat, smooth=True)

    # Top cute rounded button finial (ends strictly at Y = 7.20m!)
    mb.sphere(0.24, m["crown_gold"], pos=(0.0, 7.06, 0.0), scale=(1.0, 0.58, 1.0), segments=22, rings=12)
    # Equator glossy cream bunting collar band + cute decorative dots
    mb.torus(2.38, 0.085, m["white"], pos=(0.0, 5.20, 0.0), axis='Y', major_seg=48, minor_seg=12)
    for g in range(n_gores):
        ang = ((g + 0.5) / n_gores) * 2.0 * math.pi
        mb.sphere(0.11, m["crown_gold"], pos=(math.cos(ang) * 2.46, 5.20, math.sin(ang) * 2.46),
                  segments=14, rings=10)
    # Balloon mouth skirt collar + glowing tiny burner ember
    mb.cylinder(0.62, 0.24, m["navy"], pos=(0.0, 2.38, 0.0), r_bottom=0.52,
                axis='Y', bevel=0.05, segments=28)
    mb.torus(0.56, 0.055, m["crown_gold"], pos=(0.0, 2.27, 0.0), axis='Y', major_seg=28, minor_seg=12)
    mb.sphere(0.22, m["flame_glow"], pos=(0.0, 2.12, 0.0), scale=(0.85, 1.25, 0.85), segments=16, rings=10)

    # 4 smooth curved suspension ropes from mouth collar to basket rim corners
    for cx, cz in ((-0.52, -0.52), (0.52, -0.52), (0.52, 0.52), (-0.52, 0.52)):
        pts = [
            (cx * 0.72, 2.28, cz * 0.72),
            (cx * 0.90, 1.65, cz * 0.90),
            (cx * 1.00, 1.05, cz * 1.00),
        ]
        mb.tube(pts, 0.036, m["rope"], sides=10)

    # Chunky rounded cream & tan woven-style toy basket (base strictly at Y = 0.0!)
    mb.rounded_box((1.24, 1.04, 1.24), m["basket_tan"], pos=(0.0, 0.52, 0.0),
                   bevel=0.20, segments=4, bulge=0.08)
    # Horizontal ribbed woven bands
    for ry, rmat in ((0.26, m["basket_rim"]), (0.54, m["cream"]), (0.80, m["basket_rim"])):
        mb.rounded_box((1.30, 0.11, 1.30), rmat, pos=(0.0, ry, 0.0), bevel=0.045, segments=3)
    # Thick cushioned rim bolster at top of basket
    mb.rounded_box((1.38, 0.18, 1.38), m["cream"], pos=(0.0, 1.05, 0.0), bevel=0.075, segments=4)
    # Tiny cute sandbag puffs hanging on front/back rim sides
    for sx in (-0.70, 0.70):
        mb.sphere(0.14, m["pastel_coral"], pos=(sx, 0.86, 0.0), scale=(0.82, 1.22, 0.88), segments=14, rings=10)

    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_COURSE, "bg_hot_air_balloon.glb"),
               ao_cfg={"samples": 8, "distance": 1.3, "floor_val": 0.58, "gamma": 0.78})


def build_bg_pinwheel_tower(m):
    """NEW: Cheerful white/navy pastel tower (~6.2m tall, base Y=0) + child PinwheelBlades at (0,5.2,0.55)."""
    root = make_empty("BgPinwheelTower")
    tw = MeshBuilder("PinwheelTower", uv_scale=0.32)

    # Wide rounded toy plinth base (Y = 0 .. 0.42)
    tw.cylinder(1.45, 0.42, m["navy"], pos=(0.0, 0.21, 0.0),
                axis='Y', bevel=0.11, bevel_segs=4, segments=32)
    tw.torus(1.22, 0.09, m["mint_bg"], pos=(0.0, 0.42, 0.0), axis='Y', major_seg=32, minor_seg=12)

    # Alternating tapered white & soft navy tower tiers up to Y = 4.95
    tiers = [
        (0.86, 0.90, 1.18, 1.08, m["white"]),
        (1.74, 0.90, 1.06, 0.96, m["tower_navy"]),
        (2.62, 0.90, 0.94, 0.85, m["white"]),
        (3.50, 0.90, 0.83, 0.75, m["tower_navy"]),
        (4.42, 0.98, 0.74, 0.68, m["white"]),
    ]
    for ty, th, rb, rt, tmat in tiers:
        tw.cylinder(rt, th, tmat, r_bottom=rb, pos=(0.0, ty, 0.0),
                    axis='Y', bevel=0.065, bevel_segs=3, segments=32)
    # Soft collar gallery ring around top balcony
    tw.cylinder(0.95, 0.24, m["navy"], pos=(0.0, 4.96, 0.0),
                axis='Y', bevel=0.075, bevel_segs=3, segments=32)
    tw.torus(0.90, 0.075, m["cream"], pos=(0.0, 5.10, 0.0), axis='Y', major_seg=32, minor_seg=12)
    # Cute miniature rounded tower window facing +Z
    tw.rounded_box((0.46, 0.62, 0.22), m["cream"], pos=(0.0, 2.65, 0.84), bevel=0.09, segments=3)
    tw.rounded_box((0.32, 0.46, 0.16), m["pastel_sky"], pos=(0.0, 2.65, 0.90), bevel=0.06, segments=3)
    # Cute rounded coral doorway at bottom +Z
    tw.rounded_box((0.68, 0.95, 0.28), m["cream"], pos=(0.0, 0.78, 1.06), bevel=0.14, segments=4)
    tw.rounded_box((0.48, 0.76, 0.20), m["pastel_coral"], pos=(0.0, 0.76, 1.13), bevel=0.10, segments=4)

    # Domed pastel roof cap reaching Y = 6.20m
    tw.sphere(0.84, m["pastel_coral"], pos=(0.0, 5.26, 0.0), scale=(1.0, 1.02, 1.0), segments=32, rings=18)
    tw.sphere(0.18, m["crown_gold"], pos=(0.0, 6.08, 0.0), segments=20, rings=12)
    # Pinwheel mounting bracket protruding strictly to hub (0, 5.20, 0.55)!
    tw.cylinder(0.22, 0.62, m["navy"], pos=(0.0, 5.20, 0.45), axis='Z', bevel=0.05, segments=22)
    tw.build(parent=root)

    # Child PinwheelBlades pivoted strictly at (0, 5.20, 0.55), spins cleanly around local Z!
    pw = MeshBuilder("PinwheelBlades", uv_scale=0.5)
    pw.cylinder(0.22, 0.18, m["white"], pos=(0.0, 0.0, 0.18), axis='Z', bevel=0.05, segments=24)
    sail_mats = [m["pastel_coral"], m["sun_gold"], m["cyan"], m["pastel_mint"]]
    # Sculpted curved origami pinwheel sails (4 glossy rainbow-pastel blades!)
    for i in range(4):
        ang = math.radians(i * 90.0)
        rot_z = Euler((0.0, 0.0, ang), 'XYZ').to_matrix()
        sub = bmesh.new()
        u_steps, v_steps = 8, 6
        grid = []
        for iv in range(v_steps + 1):
            tv = iv / v_steps  # radial 0.14 -> 1.82m
            r = 0.14 + tv * 1.68
            row = []
            for iu in range(u_steps + 1):
                tu = iu / u_steps  # width curling playfully like a toy pinwheel!
                w = (0.18 + tv * 0.88) * (1.0 - 0.18 * tv * tv)
                y_loc = (tu - 0.18) * w
                # Gentle curved fold cup so each sail catches gorgeous specular highlights!
                z_loc = 0.22 + 0.16 * math.sin(tu * math.pi) * (0.4 + 0.6 * tv) - 0.14 * (tu - 0.5) * tv
                p_g = rot_z @ Vector((r, y_loc, z_loc))
                row.append(sub.verts.new(g2b(p_g.x, p_g.y, p_g.z)))
            grid.append(row)
        for iv in range(v_steps):
            for iu in range(u_steps):
                sub.faces.new((grid[iv][iu], grid[iv + 1][iu], grid[iv + 1][iu + 1], grid[iv][iu + 1]))
        # Solidify cleanly so sails are thick chunky vinyl (ZERO paper-thin backface artifacts!)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        geom = bmesh.ops.solidify(sub, geom=list(sub.faces), thickness=0.075)["geom"]
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        pw._merge_sub(sub, sail_mats[i], smooth=True)
    # Glossy central nose button dome
    pw.sphere(0.24, m["crown_gold"], pos=(0.0, 0.0, 0.34), scale=(1.0, 1.0, 0.72), segments=24, rings=14)
    pw.torus(0.23, 0.036, m["white"], pos=(0.0, 0.0, 0.28), axis='Z', major_seg=24, minor_seg=10)
    pw.build(parent=root, local_pos_g=(0.0, 5.20, 0.55))

    export_glb(root, os.path.join(DIR_COURSE, "bg_pinwheel_tower.glb"),
               ao_cfg={"samples": 8, "distance": 1.3, "floor_val": 0.54,
                       "ground_y": 0.0, "isolate_names": ["PinwheelBlades"]})


def build_victory_podium_3d(m):
    """
    NEW: Chunky rounded 3-tier glossy toy Victory Podium (minY = 0.0)!
    Exact top standing surfaces:
      - 1st Center (Gold #FFD43B):      ( 0.00, 1.60, 0.00)
      - 2nd Left   (Turquoise #12B8D6): (-2.35, 1.10, 0.00)
      - 3rd Right  (Coral #FF4D4F):     (+2.35, 0.78, 0.00)
    Embossed rounded 3D '1', '2', '3' plaques facing +Z!
    """
    root = make_empty("VictoryPodium")
    mb = MeshBuilder("VictoryPodiumBase", uv_scale=0.38)

    # Soft beveled cloud-white plinth base (minY strictly 0.0, height 0.18m)
    mb.rounded_box((7.30, 0.18, 2.95), m["white"], pos=(0.0, 0.09, 0.0),
                   bevel=0.075, segments=4)
    # Navy lower trim skirt strip
    mb.rounded_box((7.42, 0.08, 3.06), m["navy"], pos=(0.0, 0.04, 0.0),
                   bevel=0.032, segments=3)
    # Cute decorative golden stud pips along front +Z plinth
    for sx in (-3.20, -2.35, -1.30, 0.0, 1.30, 2.35, 3.20):
        mb.sphere(0.055, m["crown_gold"], pos=(sx, 0.10, 1.48), scale=(1.0, 1.0, 0.55), segments=14, rings=10)

    # 3 Chunky rounded podium blocks sitting cleanly on plinth Y=0.16..top_y!
    tiers = [
        (0.00, 1.60, 2.12, 2.12, m["sun_gold"], m["crown_gold"]),
        (-2.35, 1.10, 2.00, 1.96, m["cyan"], m["white"]),
        (2.35, 0.78, 2.00, 1.96, m["coral"], m["white"]),
    ]
    for tx, top_y, tw, td, body_mat, trim_mat in tiers:
        body_h = top_y - 0.16
        cy = 0.16 + body_h * 0.5
        # Main plump beveled tier block ending STRICTLY at top_y!
        mb.rounded_box((tw, body_h, td), body_mat, pos=(tx, cy, 0.0),
                       bevel=0.14, segments=5, bulge=0.03)
        # Soft rounded top trim collar flush beneath top plane (zero lip interfering with feet!)
        mb.rounded_box((tw + 0.14, 0.11, td + 0.14), trim_mat, pos=(tx, top_y - 0.11, 0.0),
                       bevel=0.050, segments=4)
        # Cream recessed standing cushion pad strictly flush at top_y
        mb.rounded_box((tw - 0.24, 0.045, td - 0.24), m["cream"], pos=(tx, top_y - 0.0225, 0.0),
                       bevel=0.020, segments=3)
        # Rounded navy front medallion backing plate facing +Z
        med_y = max(0.45, 0.16 + body_h * 0.44)
        med_z = td * 0.5 + 0.02
        mb.cylinder(0.40 if tx == 0 else 0.34, 0.11, m["navy_dark"],
                    pos=(tx, med_y, med_z), axis='Z', bevel=0.038, bevel_segs=3, segments=32)
        mb.torus(0.39 if tx == 0 else 0.33, 0.042, m["crown_gold"] if tx == 0 else m["white"],
                 pos=(tx, med_y, med_z + 0.04), axis='Z', major_seg=32, minor_seg=12)

    mb.build(parent=root)

    # Real embossed sculpted 3D rounded numerals '1', '2', '3' facing +Z!
    num_specs = [
        ("Plaque1", "1", 0.00, 0.16 + (1.60 - 0.16) * 0.44, 1.06 + 0.075, 0.62, m["crown_gold"]),
        ("Plaque2", "2", -2.35, 0.16 + (1.10 - 0.16) * 0.44, 0.98 + 0.075, 0.52, m["white"]),
        ("Plaque3", "3", 2.35, max(0.45, 0.16 + (0.78 - 0.16) * 0.44), 0.98 + 0.075, 0.50, m["white"]),
    ]
    for pname, digit, px, py, pz, psize, pmat in num_specs:
        txt_obj = make_beveled_text_obj(
            pname, digit, size=psize, extrude=0.036, bevel_depth=0.018,
            mat=pmat, pos_g=(px, py - psize * 0.04, pz), bevel_res=3
        )
        txt_obj.parent = root

    export_glb(root, os.path.join(DIR_COURSE, "victory_podium_3d.glb"),
               ao_cfg={"samples": 12, "distance": 0.95, "floor_val": 0.52, "ground_y": 0.0})


# ---------------------------------------------------------------------------
# E. 6 Upgraded Plush-Vinyl Traps (~1.82m x 1.82m footprint!)
# ---------------------------------------------------------------------------
def build_trap_spring_flipper(m):
    root = make_empty("TrapSpringFlipper")
    base = MeshBuilder("SpringBase", uv_scale=0.6)
    base.rounded_box((1.84, 0.15, 1.84), m["tangerine"], pos=(0.0, 0.075, 0.0),
                     bevel=0.056, segments=4)
    base.rounded_box((1.44, 0.095, 1.44), m["dark_pit"], pos=(0.0, 0.105, 0.0),
                     bevel=0.022, segments=3)
    for cx in (-0.78, 0.78):
        for cz in (-0.78, 0.78):
            base.rounded_box((0.28, 0.20, 0.28), m["navy"], pos=(cx, 0.10, cz), bevel=0.062, segments=4)
            base.sphere(0.052, m["chrome"], pos=(cx, 0.202, cz), scale=(1.0, 0.52, 1.0), segments=14, rings=10)
    for hx in (-0.54, 0.54):
        base.cylinder(0.094, 0.26, m["navy"], pos=(hx, 0.16, 0.76), axis='X', bevel=0.026, segments=22)
    base.cylinder(0.054, 1.50, m["chrome"], pos=(0.0, 0.16, 0.76), axis='X', bevel=0.014, segments=20)
    # Beefy gleaming chrome helical spring coil inside pit
    spring_pts = []
    for i in range(48):
        t = i / 47.0
        ang = t * 2.0 * math.pi * 3.5
        r = 0.38
        spring_pts.append((math.cos(ang) * r, 0.10 + t * 0.22, -0.10 + math.sin(ang) * r))
    base.tube(spring_pts, 0.054, m["chrome"], sides=14)
    base.build(parent=root)

    fp = MeshBuilder("FlipperPlate", uv_scale=0.6)
    fp.rounded_box((1.50, 0.125, 1.52), m["tangerine"], pos=(0.0, 0.062, -0.76),
                   bevel=0.048, segments=4)
    fp.rounded_box((1.24, 0.052, 1.24), m["navy"], pos=(0.0, 0.108, -0.76),
                   bevel=0.024, segments=3)
    fp.chevron_xz(0.94, 0.56, 0.23, 0.058, m["white"], pos=(0.0, 0.128, -0.96),
                  dir_sign=-1.0, bevel=0.020, bevel_segs=3)
    fp.chevron_xz(0.78, 0.45, 0.19, 0.058, m["sun_gold"], pos=(0.0, 0.128, -0.44),
                  dir_sign=-1.0, bevel=0.020, bevel_segs=3)
    for hx in (-0.28, 0.28):
        fp.cylinder(0.096, 0.24, m["steel"], pos=(hx, 0.0, 0.0), axis='X', bevel=0.024, segments=20)
    fp.build(parent=root, local_pos_g=(0.0, 0.16, 0.76))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_spring_flipper.glb"),
               ao_cfg={"samples": 10, "distance": 0.65, "floor_val": 0.50,
                       "ground_y": 0.0, "isolate_names": ["FlipperPlate"]})


def build_trap_ice_slip(m):
    root = make_empty("TrapIceSlip")
    mb = MeshBuilder("IceSlip", uv_scale=0.6)
    mb.rounded_box((1.84, 0.105, 1.84), m["navy"], pos=(0.0, 0.0525, 0.0), bevel=0.045, segments=4)
    mb.rounded_box((1.76, 0.122, 1.76), m["ice_frost"], pos=(0.0, 0.061, 0.0), bevel=0.048, segments=4)
    mb.rounded_box((1.60, 0.136, 1.60), m["ice"], pos=(0.0, 0.068, 0.0), bevel=0.052, segments=4)
    for sx in (-0.42, 0.42):
        mb.rounded_box((0.28, 0.032, 1.40), m["ice_deep"], pos=(sx, 0.124, 0.0), bevel=0.016, segments=3)
    for cz in (-0.42, 0.04, 0.48):
        mb.chevron_xz(1.18, 0.41, 0.18, 0.048, m["ice_frost"], pos=(0.0, 0.122, cz),
                      dir_sign=-1.0, bevel=0.022, bevel_segs=3, smooth=True)
    # Cute rounded beveled ice crystal clusters at corners (no harsh low-poly spikes!)
    for cx in (-0.72, 0.72):
        for cz in (-0.72, 0.72):
            mb.rounded_box((0.15, 0.12, 0.15), m["ice_frost"], pos=(cx, 0.135, cz),
                           rot_deg=(12, 35, 10), bevel=0.036, segments=3)
            mb.rounded_box((0.10, 0.09, 0.10), m["ice"], pos=(cx * 0.88, 0.145, cz * 0.88),
                           rot_deg=(-15, 15, 18), bevel=0.028, segments=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_TRAPS, "trap_ice_slip.glb"),
               ao_cfg={"samples": 10, "distance": 0.55, "floor_val": 0.62, "ground_y": 0.0})


def build_trap_turbo_boost(m):
    root = make_empty("TrapTurboBoost")
    mb = MeshBuilder("TurboBoost", uv_scale=0.6)
    mb.rounded_box((1.84, 0.105, 1.84), m["navy"], pos=(0.0, 0.0525, 0.0), bevel=0.042, segments=4)
    for sx in (-0.80, 0.80):
        mb.rounded_box((0.24, 0.185, 1.82), m["navy"], pos=(sx, 0.092, 0.0), bevel=0.068, segments=4)
        for pz in (-0.52, 0.0, 0.52):
            mb.rounded_box((0.118, 0.046, 0.27), m["cyan_glow"], pos=(sx, 0.175, pz),
                           bevel=0.020, segments=3)
    mb.rounded_box((1.40, 0.136, 1.56), m["sun_gold"], pos=(0.0, 0.074, 0.0), bevel=0.036, segments=4)
    for rz in (-0.80, 0.80):
        mb.cylinder(0.090, 1.48, m["chrome"], pos=(0.0, 0.088, rz), axis='X', bevel=0.026, segments=26)
    for cz, cmat in ((-0.46, m["white"]), (0.02, m["tangerine"]), (0.50, m["white"])):
        mb.chevron_xz(1.14, 0.39, 0.175, 0.054, cmat, pos=(0.0, 0.128, cz),
                      dir_sign=-1.0, bevel=0.022, bevel_segs=3)
    mb.build(parent=root)
    export_glb(root, os.path.join(DIR_TRAPS, "trap_turbo_boost.glb"),
               ao_cfg={"samples": 10, "distance": 0.55, "floor_val": 0.54, "ground_y": 0.0})


def build_trap_boxing_wall(m):
    root = make_empty("TrapBoxingWall")
    base = MeshBuilder("BoxingPlate", uv_scale=0.6)
    base.rounded_box((1.82, 1.82, 0.18), m["cyan"], pos=(0.0, 0.0, 0.09), bevel=0.068, segments=4)
    for cx in (-0.74, 0.74):
        for cy in (-0.74, 0.74):
            base.cylinder(0.122, 0.115, m["navy"], pos=(cx, cy, 0.175), axis='Z', bevel=0.032, segments=22)
            base.sphere(0.054, m["chrome"], pos=(cx, cy, 0.232), scale=(1.0, 1.0, 0.55), segments=16, rings=10)
    base.torus(0.58, 0.082, m["white"], pos=(0.0, 0.0, 0.18), axis='Z', major_seg=34, minor_seg=14)
    base.cylinder(0.52, 0.068, m["navy_dark"], pos=(0.0, 0.0, 0.155), axis='Z', bevel=0.020, segments=28)
    base.build(parent=root)

    sc = MeshBuilder("ScissorSpring", uv_scale=0.8)
    for sy in (-0.20, 0.20):
        sc.rounded_box((0.072, 0.052, 0.56), m["chrome"], pos=(0.0, sy, 0.22), rot_deg=(0, 38, 0), bevel=0.018, segments=3)
        sc.rounded_box((0.072, 0.052, 0.56), m["steel"], pos=(0.0, sy, 0.22), rot_deg=(0, -38, 0), bevel=0.018, segments=3)
    for sx in (-0.16, 0.16):
        sc.rounded_box((0.058, 0.058, 0.52), m["chrome"], pos=(sx, 0.0, 0.22), rot_deg=(34, 0, 0), bevel=0.018, segments=3)
        sc.rounded_box((0.058, 0.058, 0.52), m["steel"], pos=(sx, 0.0, 0.22), rot_deg=(-34, 0, 0), bevel=0.018, segments=3)
    sc.cylinder(0.11, 0.075, m["navy"], pos=(0.0, 0.0, 0.22), axis='Y', bevel=0.02, segments=20)
    sc.build(parent=root, local_pos_g=(0.0, 0.0, 0.16))

    gl = MeshBuilder("GloveHead", uv_scale=0.55)
    gl.cylinder(0.34, 0.30, m["white"], r_bottom=0.28, pos=(0.0, 0.0, 0.08),
                axis='Z', bevel=0.072, bevel_segs=4, segments=32)
    gl.torus(0.32, 0.048, m["coral"], pos=(0.0, 0.0, 0.04), axis='Z', major_seg=28, minor_seg=12)
    gl.sphere(0.49, m["coral"], pos=(0.0, 0.02, 0.50), scale=(1.02, 0.94, 1.06), segments=34, rings=22)
    gl.sphere(0.40, m["coral"], pos=(0.0, 0.04, 0.74), scale=(1.10, 0.88, 0.76), segments=28, rings=18)
    gl.sphere(0.24, m["coral"], pos=(0.42, -0.10, 0.44), rot_deg=(12, -18, 0),
              scale=(0.82, 0.88, 1.38), segments=24, rings=16)
    gl.rounded_box((0.28, 0.15, 0.095), m["white"], pos=(0.0, -0.27, 0.26), bevel=0.042, segments=3)
    gl.build(parent=root, local_pos_g=(0.0, 0.0, 0.60))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_boxing_wall.glb"),
               ao_cfg={"samples": 10, "distance": 0.65, "floor_val": 0.50,
                       "back_wall_z": 0.0, "isolate_names": ["ScissorSpring", "GloveHead"]})


def build_trap_wind_turbine(m):
    root = make_empty("TrapWindTurbine")
    base = MeshBuilder("TurbineCowling", uv_scale=0.55)
    base.rounded_box((1.82, 1.82, 0.17), m["cyan"], pos=(0.0, 0.0, 0.085), bevel=0.068, segments=4)
    for cx in (-0.74, 0.74):
        for cy in (-0.74, 0.74):
            base.cylinder(0.112, 0.112, m["navy"], pos=(cx, cy, 0.165), axis='Z', bevel=0.030, segments=20)
            base.sphere(0.052, m["chrome"], pos=(cx, cy, 0.222), scale=(1.0, 1.0, 0.55), segments=14, rings=8)
    base.cylinder(0.68, 0.13, m["navy_dark"], pos=(0.0, 0.0, 0.16), axis='Z', bevel=0.025, segments=36)
    base.torus(0.73, 0.120, m["cyan"], pos=(0.0, 0.0, 0.33),
               axis='Z', major_seg=42, minor_seg=18, scale=(1.0, 1.0, 2.25))
    base.torus(0.76, 0.084, m["white"], pos=(0.0, 0.0, 0.59), axis='Z', major_seg=42, minor_seg=14)
    base.torus(0.79, 0.042, m["navy"], pos=(0.0, 0.0, 0.635), axis='Z', major_seg=42, minor_seg=12)
    base.cylinder(0.16, 0.24, m["steel"], pos=(0.0, 0.0, 0.24), axis='Z', bevel=0.025, segments=24)
    base.build(parent=root)

    fb = MeshBuilder("FanBlades", uv_scale=0.6)
    fb.cylinder(0.21, 0.18, m["navy"], pos=(0.0, 0.0, -0.02), axis='Z', bevel=0.04, segments=28)
    fb.sphere(0.20, m["sun_gold"], pos=(0.0, 0.0, 0.065), scale=(1.0, 1.0, 0.94), segments=26, rings=16)
    fb.sphere(0.072, m["chrome"], pos=(0.0, 0.0, 0.225), scale=(1.0, 1.0, 0.55), segments=16, rings=10)
    for i in range(4):
        ang_deg = i * 90.0
        ang_rad = math.radians(ang_deg)
        ca, sa = math.cos(ang_rad), math.sin(ang_rad)
        bmat = m["white"] if i % 2 == 0 else m["sun_gold"]
        fb.rounded_box((0.58, 0.27, 0.068), bmat,
                       pos=(ca * 0.36, sa * 0.36, 0.0),
                       rot_deg=(24.0 * math.cos(ang_rad), -24.0 * math.sin(ang_rad), ang_deg),
                       bevel=0.032, segments=4, bulge=0.18)
        fb.cylinder(0.058, 0.18, m["chrome"], pos=(ca * 0.16, sa * 0.16, -0.01),
                    rot_deg=(0, 0, ang_deg), axis='X', segments=16)
    fb.build(parent=root, local_pos_g=(0.0, 0.0, 0.44))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_wind_turbine.glb"),
               ao_cfg={"samples": 10, "distance": 0.65, "floor_val": 0.50,
                       "back_wall_z": 0.0, "isolate_names": ["FanBlades"]})


def build_trap_pendulum_mallet(m):
    root = make_empty("TrapPendulumMallet")
    br = MeshBuilder("PendulumMount", uv_scale=0.55)
    br.rounded_box((1.80, 0.18, 1.40), m["navy"], pos=(0.0, -0.09, 0.0), bevel=0.060, segments=4)
    br.rounded_box((1.48, 0.09, 1.08), m["cyan"], pos=(0.0, -0.16, 0.0), bevel=0.038, segments=3)
    for bx in (-0.72, 0.72):
        for bz in (-0.50, 0.50):
            br.cylinder(0.082, 0.10, m["chrome"], pos=(bx, -0.18, bz), axis='Y', bevel=0.024, segments=18)
    for ex in (-0.42, 0.42):
        br.rounded_box((0.16, 0.38, 0.40), m["navy_dark"], pos=(ex, -0.22, 0.0), bevel=0.062, segments=4)
    br.cylinder(0.10, 1.10, m["chrome"], pos=(0.0, -0.24, 0.0), axis='X', bevel=0.026, segments=24)
    br.build(parent=root)

    pa = MeshBuilder("PendulumArm", uv_scale=0.5)
    pa.cylinder(0.18, 0.70, m["coral"], pos=(0.0, -0.24, 0.0), axis='X', bevel=0.056, segments=26)
    for sx in (-0.22, 0.22):
        pa.cylinder(0.064, 2.58, m["chrome"], pos=(sx, -1.53, 0.0), axis='Y', bevel=0.015, segments=22)
    for cy in (-1.02, -1.88):
        pa.rounded_box((0.66, 0.19, 0.26), m["navy"], pos=(0.0, cy, 0.0), bevel=0.060, segments=4)
    pa.cylinder(0.56, 1.54, m["coral"], pos=(0.0, -2.82, 0.0),
                axis='X', bevel=0.115, bevel_segs=4, segments=38)
    for side in (-1.0, 1.0):
        pa.cylinder(0.59, 0.26, m["crown_gold"], pos=(side * 0.58, -2.82, 0.0),
                    axis='X', bevel=0.072, bevel_segs=4, segments=38)
        pa.sphere(0.48, m["crown_gold"], pos=(side * 0.73, -2.82, 0.0),
                  scale=(0.32, 1.0, 1.0), segments=28, rings=16)
        pa.cylinder(0.16, 0.095, m["white"], pos=(side * 0.87, -2.82, 0.0),
                    axis='X', bevel=0.036, segments=22)
    pa.torus(0.555, 0.058, m["white"], pos=(0.0, -2.82, 0.0), axis='X', major_seg=38, minor_seg=14)
    pa.build(parent=root, local_pos_g=(0.0, 0.0, 0.0))
    export_glb(root, os.path.join(DIR_TRAPS, "trap_pendulum_mallet.glb"),
               ao_cfg={"samples": 10, "distance": 0.90, "floor_val": 0.50,
                       "isolate_names": ["PendulumArm"]})


# ---------------------------------------------------------------------------
# Asset Manifest & GLB Binary Verification (including COLOR_0 AO check!)
# ---------------------------------------------------------------------------
ASSET_MANIFEST = [
    ("char", os.path.join(DIR_CHARS, "zodiac_block_base.glb"), build_zodiac_block_base,
     ["Torso", "BellyPanel", "HeadPivot", "HeadBlock", "FacePlate",
      "EyeL", "EyeR", "CheekL", "CheekR", "HeadSlot", "ArmL", "ArmR", "LegL", "LegR", "BackSlot"]),
    ("head", os.path.join(DIR_COSMETICS, "head_dragon.glb"), build_head_dragon, ["DragonHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_tiger.glb"), build_head_tiger, ["TigerHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_rabbit.glb"), build_head_rabbit, ["RabbitHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_ox.glb"), build_head_ox, ["OxHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_rooster.glb"), build_head_rooster, ["RoosterHeadgear"]),
    ("head", os.path.join(DIR_COSMETICS, "head_pig.glb"), build_head_pig, ["PigHeadgear"]),
    ("back", os.path.join(DIR_COSMETICS, "back_dragon_wings.glb"), build_back_dragon_wings, ["DragonWings"]),
    ("back", os.path.join(DIR_COSMETICS, "back_tiger_tail.glb"), build_back_tiger_tail, ["TigerTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_rabbit_tail.glb"), build_back_rabbit_tail, ["RabbitTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_ox_tail.glb"), build_back_ox_tail, ["OxTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_rooster_wings.glb"), build_back_rooster_wings, ["RoosterWings"]),
    ("back", os.path.join(DIR_COSMETICS, "back_pig_tail.glb"), build_back_pig_tail, ["PigTail"]),
    ("back", os.path.join(DIR_COSMETICS, "back_windup_key.glb"), build_back_windup_key, ["WindupKey"]),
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
    ("course", os.path.join(DIR_COURSE, "bg_hot_air_balloon.glb"), build_bg_hot_air_balloon, ["HotAirBalloon"]),
    ("course", os.path.join(DIR_COURSE, "bg_pinwheel_tower.glb"), build_bg_pinwheel_tower, ["PinwheelTower", "PinwheelBlades"]),
    ("course", os.path.join(DIR_COURSE, "victory_podium_3d.glb"), build_victory_podium_3d, ["VictoryPodiumBase", "Plaque1", "Plaque2", "Plaque3"]),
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
        magic, version, _ = struct.unpack("<4sII", header)
        chunk_len, _ = struct.unpack("<II", f.read(8))
        json_bytes = f.read(chunk_len)
        bin_len, _ = struct.unpack("<II", f.read(8))
        bin_bytes = f.read(bin_len)
    assert magic == b"glTF", f"Bad magic in {filepath}: {magic}"
    assert version == 2, f"Bad glTF version in {filepath}: {version}"
    assert size > 2048, f"GLB too small ({size}B): {filepath}"
    gltf = json.loads(json_bytes.decode("utf-8"))
    nodes = gltf.get("nodes", [])
    node_names = [n.get("name", "") for n in nodes]
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])
    bvs = gltf.get("bufferViews", [])

    has_texcoord0 = all("TEXCOORD_0" in p.get("attributes", {}) for m in meshes for p in m.get("primitives", []))
    has_normals = all("NORMAL" in p.get("attributes", {}) for m in meshes for p in m.get("primitives", []))
    has_color0 = all("COLOR_0" in p.get("attributes", {}) for m in meshes for p in m.get("primitives", []))

    cmin, cmax = 1.0, 0.0
    for mesh in meshes:
        for p in mesh.get("primitives", []):
            ci = p.get("attributes", {}).get("COLOR_0")
            if ci is not None:
                acc = accessors[ci]
                bv = bvs[acc["bufferView"]]
                off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
                cnt = acc["count"]
                ctype = acc["componentType"]
                comps = 4 if acc["type"] == "VEC4" else 3
                if ctype == 5123:  # UNSIGNED_SHORT
                    arr = np.frombuffer(bin_bytes, dtype=np.uint16, count=cnt * comps, offset=off).reshape(-1, comps) / 65535.0
                elif ctype == 5121:  # UNSIGNED_BYTE
                    arr = np.frombuffer(bin_bytes, dtype=np.uint8, count=cnt * comps, offset=off).reshape(-1, comps) / 255.0
                else:
                    arr = np.frombuffer(bin_bytes, dtype=np.float32, count=cnt * comps, offset=off).reshape(-1, comps)
                cmin = min(cmin, float(arr[:, 0].min()))
                cmax = max(cmax, float(arr[:, 0].max()))

    g_min = [1e9, 1e9, 1e9]
    g_max = [-1e9, -1e9, -1e9]
    child_to_parent = {c: idx for idx, n in enumerate(nodes) for c in n.get("children", [])}

    def world_translation(idx):
        t = [0.0, 0.0, 0.0]
        cur = idx
        while cur is not None:
            nt = nodes[cur].get("translation", [0.0, 0.0, 0.0])
            t[0] += nt[0]; t[1] += nt[1]; t[2] += nt[2]
            cur = child_to_parent.get(cur)
        return t

    for idx, n in enumerate(nodes):
        if "mesh" in n:
            wt = world_translation(idx)
            for prim in meshes[n["mesh"]].get("primitives", []):
                pa = accessors[prim["attributes"]["POSITION"]]
                for k in range(3):
                    g_min[k] = min(g_min[k], pa["min"][k] + wt[k])
                    g_max[k] = max(g_max[k], pa["max"][k] + wt[k])

    return {
        "size": size,
        "nodes": node_names,
        "node_details": {n.get("name", ""): [round(v, 4) for v in n.get("translation", [0, 0, 0])] for n in nodes},
        "texcoord0": has_texcoord0,
        "normals": has_normals,
        "color0": has_color0,
        "ao_r_range": [round(cmin, 3), round(cmax, 3)],
        "min": [round(x, 3) for x in g_min],
        "max": [round(x, 3) for x in g_max],
        "dims": [round(g_max[k] - g_min[k], 3) for k in range(3)],
    }


def verify_all_glbs():
    print(f"\n=== VERIFYING ALL {len(ASSET_MANIFEST)} EXPORTED GLBs (+ COLOR_0 AO) ===")
    report = {}
    for _, path, _, req_nodes in ASSET_MANIFEST:
        assert os.path.exists(path), f"MISSING GLB: {path}"
        info = parse_glb_info(path)
        for rn in req_nodes:
            assert rn in info["nodes"], f"Missing node '{rn}' in {path}! Found: {info['nodes']}"
        assert info["texcoord0"], f"Missing TEXCOORD_0 in {path}"
        assert info["normals"], f"Missing NORMAL in {path}"
        assert info["color0"], f"Missing COLOR_0 vertex AO in {path}!"
        assert info["ao_r_range"][0] > 0.25 and info["ao_r_range"][1] <= 1.001, (
            f"Suspicious AO range {info['ao_r_range']} in {path}"
        )
        name = os.path.basename(path)
        report[name] = info
        print(f"  OK {name:28s} | {info['size']:7d}B | AO={info['ao_r_range']} | dims={info['dims']} | minY={info['min'][1]:+.3f} maxY={info['max'][1]:+.3f}")
    report_path = os.path.join(DIR_OUT_SHEETS, "glb_verification_report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"=== ALL {len(ASSET_MANIFEST)} GLBs PASSED WITH COLOR_0 AO! Report: {report_path} ===\n")
    return report


def main():
    t0 = time.time()
    print("=== [1/4] GENERATING 512x512 SEAMLESS CUSHION TILE TEXTURES ===")
    generate_tile_textures()

    print(f"\n=== [2/4] GENERATING {len(ASSET_MANIFEST)} SCULPTURAL V2 GLBs + CYCLES VERTEX AO ===")
    for _, _, fn, _ in ASSET_MANIFEST:
        m = reset_scene()
        fn(m)
    t_glb = time.time()
    print(f"[TIMING] Textures + 35 GLBs + AO bakes: {t_glb - t0:.1f}s")

    verify_all_glbs()

    # Delegate Cycles UI icons, 3D logo & visual contact sheets to sibling module!
    sys.path.insert(0, DIR_OUT_SHEETS)
    import v2_textures_and_icons
    print("=== [3/4] RENDERING 3D LOGO + 16 GLOSSY TRANSPARENT 3D ICONS ===")
    v2_textures_and_icons.render_all_ui_assets()
    print("=== [4/4] RENDERING V2 VERIFICATION CONTACT SHEETS ===")
    v2_textures_and_icons.render_v2_assets_sheet()
    v2_textures_and_icons.stitch_ui_icons_sheet()
    print(f"=== COMPLETE in {time.time() - t0:.1f}s ===")


if __name__ == "__main__":
    main()
