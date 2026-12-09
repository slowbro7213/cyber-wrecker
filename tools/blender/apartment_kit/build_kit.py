"""Build the apartment facade modular kit (meshes, tiling textures, materials, GLB).

Run from the project root (Blender 5.1+):
    blender --background --factory-startup --python tools/blender/apartment_kit/build_kit.py
    blender ... --python tools/blender/apartment_kit/build_kit.py -- --preview <out.png>
    blender ... --python tools/blender/apartment_kit/build_kit.py -- --skip-textures

Outputs (all regenerated every run, do not hand edit):
    assets/textures/apartment/T_<Set>_{BC,N,ORM}.png   seamless tiling PBR textures
    assets/materials/apartment/MAT_*.tres              Godot materials (ORM / Standard)
    assets/models/apartment/apartment_kit.glb          all kit modules, no embedded images
    assets/models/apartment/source/apartment_kit.blend source + preview scene (.gdignore)

Conventions (see AGENTS.md, 3D asset section):
    1 unit = 1 m, Blender Z up / glTF Y up. Kit grid follows scripts/core/balance.gd:
    module width 2.8 m (WALL_SEG_MAX), floor height 3.075 m (FLOOR_HEIGHT).
    Facade module origin = bottom center of its back plane. The back plane (local y = 0)
    sits on the outer face of the structural wall and the module extends outward to -Y
    (Godot: +Z). Corner modules: origin at the building corner, filling the notch
    x in [0, depth], y in [-depth, 0].
"""

from __future__ import annotations

import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import texgen  # noqa: E402  (also puts ../common on sys.path)
import bl_image  # noqa: E402
import meshkit  # noqa: E402
from meshkit import new_collection, srgb_to_linear  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
SET = "apartment"
DIR_TEX = os.path.join(ROOT, "assets", "textures", SET)
DIR_MAT = os.path.join(ROOT, "assets", "materials", SET)
DIR_MODEL = os.path.join(ROOT, "assets", "models", SET)
DIR_SOURCE = os.path.join(DIR_MODEL, "source")
RES_TEX = "res://assets/textures/%s" % SET

# ---------------------------------------------------------------- grid
W = texgen.MODULE_WIDTH        # 2.8
HW = W * 0.5
H = texgen.FLOOR_HEIGHT        # 3.075
D = 0.15                       # typical floor skin depth
DL = 0.25                      # lobby stone depth
PARAPET_H = 1.2
CROWN_H = 4.6
CROWN_D = 0.6

# ---------------------------------------------------------------- materials
# name -> texture set (None = flat), tint (sRGB), roughness, metallic
MATERIALS = {
    "MAT_Panel_Cream": ("PanelSiding", (0.89, 0.87, 0.82), 1.0, 0.0),
    "MAT_Panel_Gray": ("PanelSiding", (0.60, 0.61, 0.61), 1.0, 0.0),
    "MAT_Panel_Brown": ("PanelSiding", (0.54, 0.43, 0.38), 1.0, 0.0),
    "MAT_Panel_DarkBrown": ("PanelSiding", (0.34, 0.27, 0.24), 1.0, 0.0),
    "MAT_Stone_Limestone": ("Limestone", (1.0, 1.0, 1.0), 1.0, 0.0),
    "MAT_Stone_Granite": ("Limestone", (0.42, 0.42, 0.43), 0.8, 0.0),
    "MAT_Concrete_Raw": ("Concrete", (1.0, 1.0, 1.0), 1.0, 0.0),
    "MAT_Panel_LightGray": ("PanelSiding", (0.76, 0.75, 0.72), 1.0, 0.0),
    "MAT_Trim_White": ("PanelSiding", (0.95, 0.94, 0.91), 1.0, 0.0),
    "MAT_Metal_Frame": (None, (0.17, 0.18, 0.19), 0.42, 0.6),
    "MAT_Metal_Dark": (None, (0.13, 0.13, 0.14), 0.55, 0.4),
    "MAT_Glass_Window": (None, (0.11, 0.14, 0.16), 0.06, 0.0),
    "MAT_Glass_Rail": (None, (0.55, 0.62, 0.62), 0.05, 0.0),
    "MAT_Sign_Blank": (None, (0.80, 0.80, 0.78), 0.5, 0.0),
    "MAT_Light_Downlight": (None, (1.0, 0.95, 0.85), 0.4, 0.0),
}
# Extra settings for flat materials: alpha (transparent) or emission energy.
MAT_EXTRA = {
    "MAT_Glass_Rail": {"alpha": 0.3},
    "MAT_Light_Downlight": {"emission": 2.0},
}
# Only MAT_Panel_* are band colours (tinted per placement); MAT_Trim_* stays as authored.
PANEL_MATS = [m for m in MATERIALS if m.startswith("MAT_Panel_")]


def tile_size(mat: str) -> tuple[float, float]:
    tex = MATERIALS[mat][0]
    return texgen.TEXTURE_SETS[tex][1] if tex else (1.0, 1.0)


def tex_path(tex: str, kind: str) -> str:
    return os.path.join(DIR_TEX, "T_%s_%s.png" % (tex, kind))


def write_textures(size: int) -> None:
    for name, (fn, _tile) in texgen.TEXTURE_SETS.items():
        bl_image.write_maps(fn(size), DIR_TEX, name)
        print("[kit] texture set %s (%d px)" % (name, size))


def _load_image(path: str, colorspace: str) -> bpy.types.Image:
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    return img


def build_material(name: str) -> bpy.types.Material:
    tex, tint, rough, metal = MATERIALS[name]
    mat = bpy.data.materials.new(name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    lin = tuple(srgb_to_linear(c) for c in tint) + (1.0,)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if tex is None:
        bsdf.inputs["Base Color"].default_value = lin
        if name.startswith("MAT_Glass"):
            bsdf.inputs["Specular IOR Level"].default_value = 0.8
        extra = MAT_EXTRA.get(name, {})
        if "alpha" in extra:
            bsdf.inputs["Alpha"].default_value = extra["alpha"]
        if "emission" in extra:
            bsdf.inputs["Emission Color"].default_value = lin
            bsdf.inputs["Emission Strength"].default_value = extra["emission"]
        return mat
    uv = nt.nodes.new("ShaderNodeTexCoord")
    bc = nt.nodes.new("ShaderNodeTexImage")
    bc.image = _load_image(tex_path(tex, "BC"), "sRGB")
    orm = nt.nodes.new("ShaderNodeTexImage")
    orm.image = _load_image(tex_path(tex, "ORM"), "Non-Color")
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = _load_image(tex_path(tex, "N"), "Non-Color")
    for n in (bc, orm, nrm):
        nt.links.new(uv.outputs["UV"], n.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(bc.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = lin
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def write_godot_materials() -> None:
    """Godot-side materials. The GLB carries material names only; its .import maps
    each name to these files (use_external)."""
    os.makedirs(DIR_MAT, exist_ok=True)
    for name, (tex, tint, rough, metal) in MATERIALS.items():
        color = "Color(%.3f, %.3f, %.3f, 1)" % tint
        lines = []
        if tex is None:
            lines += ['[gd_resource type="StandardMaterial3D" format=3]', "", "[resource]",
                      'resource_name = "%s"' % name, "albedo_color = " + color,
                      "metallic = %.2f" % metal, "roughness = %.2f" % rough]
            if name.startswith("MAT_Glass"):
                lines.append("metallic_specular = 0.9")
            extra = MAT_EXTRA.get(name, {})
            if "alpha" in extra:
                lines[lines.index("albedo_color = " + color)] = (
                    "albedo_color = Color(%.3f, %.3f, %.3f, %.2f)" % (tint + (extra["alpha"],)))
                lines.append("transparency = 1")
            if "emission" in extra:
                lines += ["emission_enabled = true", "emission = " + color,
                          "emission_energy_multiplier = %.2f" % extra["emission"]]
        else:
            lines += ['[gd_resource type="ORMMaterial3D" format=3]', ""]
            for i, kind in enumerate(("BC", "ORM", "N"), 1):
                lines.append('[ext_resource type="Texture2D" path="%s/T_%s_%s.png" id="%d_%s"]'
                             % (RES_TEX, tex, kind, i, kind.lower()))
            lines += ["", "[resource]", 'resource_name = "%s"' % name,
                      "albedo_color = " + color, 'albedo_texture = ExtResource("1_bc")',
                      "roughness = %.2f" % rough, 'orm_texture = ExtResource("2_orm")',
                      "normal_enabled = true", 'normal_texture = ExtResource("3_n")',
                      "ao_enabled = true"]
        with open(os.path.join(DIR_MAT, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")


# ---------------------------------------------------------------- mesh building
class MeshBuilder(meshkit.MeshBuilder):
    """Facade builder: shared quads/boxes/skins plus aluminium windows."""

    def window(self, ox0, ox1, oz0, oz1, mullions=(), transoms=(), y_face=-D,
               frame=0.06, sill=True, glass="MAT_Glass_Window") -> None:
        """Aluminium frame + glass inside an opening. Frame depth -0.10..-0.03 from the
        back plane; glass sits inside the frame depth so mullions read in front."""
        fy0, fy1, gy = -0.10, -0.03, -0.065
        m = "MAT_Metal_Frame"
        nb = ("+y",)
        self.box(ox0, ox0 + frame, fy0, fy1, oz0, oz1, m, nb)
        self.box(ox1 - frame, ox1, fy0, fy1, oz0, oz1, m, nb)
        self.box(ox0 + frame, ox1 - frame, fy0, fy1, oz0, oz0 + frame, m, nb)
        self.box(ox0 + frame, ox1 - frame, fy0, fy1, oz1 - frame, oz1, m, nb)
        hf = frame * 0.4
        for mx in mullions:
            self.box(mx - hf, mx + hf, fy0 + 0.01, fy1, oz0 + frame, oz1 - frame, m, nb)
        for tz in transoms:
            self.box(ox0 + frame, ox1 - frame, fy0 + 0.01, fy1, tz - hf, tz + hf, m, nb)
        a, b, c, e = ox0 + frame, ox1 - frame, oz0 + frame, oz1 - frame
        self.quad([(a, gy, c), (b, gy, c), (b, gy, e), (a, gy, e)], glass)
        if sill:
            self.box(ox0 - 0.03, ox1 + 0.03, y_face - 0.045, fy1, oz0 - 0.03, oz0 + 0.005, m, ("+y",))


def make_object(name: str, mb: MeshBuilder, collection: bpy.types.Collection) -> bpy.types.Object:
    return meshkit.make_object(name, mb, collection, tile_size, HW)


# ---------------------------------------------------------------- modules
def mod_wall(width: float, mat: str) -> MeshBuilder:
    mb = MeshBuilder()
    mb.skin(-width / 2, width / 2, 0, H, -D, 0, mat)
    return mb


def mod_pilaster() -> MeshBuilder:
    """Vertical rib articulating colour bands; centred on a module joint, one floor tall."""
    mb = MeshBuilder()
    mb.box(-0.2, 0.2, -D - 0.3, -D, 0, H, "MAT_Panel_Cream", ("+y", "-z", "+z"))
    return mb


def mod_window(openings, frames, mat: str = "MAT_Panel_Cream", extra=None) -> MeshBuilder:
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0, H, -D, 0, mat, openings, reveal_to=-0.03)
    for o, (mul, tra) in zip(openings, frames):
        mb.window(*o, mullions=mul, transoms=tra)
    if extra:
        extra(mb)
    return mb


def mod_window_large() -> MeshBuilder:
    o = (-1.1, 1.1, 0.45, 2.6)
    third = (o[1] - o[0]) / 3
    return mod_window([o], [((o[0] + third, o[1] - third), (2.1,))])


def mod_window_double() -> MeshBuilder:
    a, b = (-1.2, -0.2, 0.9, 2.5), (0.2, 1.2, 0.9, 2.5)
    return mod_window([a, b], [((-0.7,), (2.05,)), ((0.7,), (2.05,))])


def mod_window_small() -> MeshBuilder:
    return mod_window([(-0.4, 0.4, 1.3, 2.3)], [((0.0,), ())])


def _vent(mb: MeshBuilder, x0, x1, z0, z1) -> None:
    """Louvered vent: dark back plate and three slats."""
    m = "MAT_Metal_Frame"
    mb.quad([(x0, -0.02, z0), (x1, -0.02, z0), (x1, -0.02, z1), (x0, -0.02, z1)], m)
    n = 3
    step = (z1 - z0) / n
    for i in range(n):
        zc = z0 + step * (i + 0.5)
        mb.box(x0, x1, -0.09, -0.03, zc - 0.012, zc + 0.012, m, ("+y",))
    mb.box(x0 - 0.03, x1 + 0.03, -D - 0.04, -0.03, z0 - 0.025, z0 + 0.005, m, ("+y",))


def mod_vent() -> MeshBuilder:
    o = (-0.55, 0.55, 2.15, 2.45)
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0, H, -D, 0, "MAT_Panel_Cream", [o], reveal_to=-0.02)
    _vent(mb, *o)
    return mb


def mod_window_small_vent() -> MeshBuilder:
    win, vent = (-0.9, -0.1, 1.2, 2.2), (0.2, 0.95, 2.15, 2.45)
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0, H, -D, 0, "MAT_Panel_Cream", [win, vent], reveal_to=-0.03)
    mb.window(*win, mullions=(-0.5,))
    _vent(mb, *vent)
    return mb


def mod_corner(depth: float, height: float, mat: str) -> MeshBuilder:
    """Fills the depth x depth notch where two skins meet at a convex corner."""
    mb = MeshBuilder()
    mb.box(0, depth, -depth, 0, 0, height, mat, ("-x", "+y", "-z", "+z"))
    return mb


def _lobby_piers(mb: MeshBuilder, pier: float, z_top: float) -> None:
    """Half piers at both module edges; neighbours complete them."""
    st = "MAT_Stone_Limestone"
    for x0, x1, skip in ((-HW, -HW + pier, ("+y", "-x")), (HW - pier, HW, ("+y", "+x"))):
        mb.box(x0, x1, -DL, 0, 0.3, z_top, st, skip)
        mb.box(x0, x1, -DL - 0.02, 0, 0, 0.3, "MAT_Stone_Granite", skip + ("-z",))


def mod_lobby_wall() -> MeshBuilder:
    mb = MeshBuilder()
    mb.box(-HW, HW, -DL, 0, 0.3, H, "MAT_Stone_Limestone", ("+y", "-x", "+x"))
    mb.box(-HW, HW, -DL - 0.02, 0, 0, 0.3, "MAT_Stone_Granite", ("+y", "-x", "+x", "-z"))
    return mb


def mod_lobby_storefront() -> MeshBuilder:
    mb = MeshBuilder()
    pier = 0.25
    _lobby_piers(mb, pier, H)
    x0, x1 = -HW + pier, HW - pier
    st = "MAT_Stone_Limestone"
    # Stone header over the sign band, sign band, kick plate, glazing
    mb.box(x0, x1, -DL, 0, 2.85, H, st, ("+y", "-x", "+x"))
    mb.box(x0, x1, -DL - 0.05, -0.05, 2.35, 2.85, "MAT_Metal_Frame", ("+y", "-x", "+x"))
    mb.box(x0, x1, -0.12, -0.02, 0.0, 0.15, "MAT_Metal_Frame", ("+y", "-z", "-x", "+x"))
    mb.window(x0, x1, 0.15, 2.35, mullions=(0.0,), transoms=(2.0,), y_face=-0.12, sill=False)
    return mb


def mod_lobby_entrance() -> MeshBuilder:
    mb = MeshBuilder()
    pier = 0.25
    _lobby_piers(mb, pier, H)
    x0, x1 = -HW + pier, HW - pier
    mb.box(x0, x1, -DL, 0, 2.6, H, "MAT_Stone_Limestone", ("+y", "-x", "+x"))
    mb.window(x0, x1, 0.0, 2.6, mullions=(-0.75, 0.0, 0.75), transoms=(2.2,), y_face=-0.12,
              sill=False)
    # Door pulls
    for x in (-0.12, 0.12):
        mb.box(x - 0.015, x + 0.015, -0.16, -0.10, 0.9, 1.6, "MAT_Metal_Frame", ("+y",))
    # Flat canopy
    mb.box(-HW - 0.1, HW + 0.1, -1.6, -DL, 2.7, 2.85, "MAT_Metal_Frame", ("+y",))
    return mb


def mod_lobby_column() -> MeshBuilder:
    """Pilotis column, origin at its base center."""
    mb = MeshBuilder()
    r = 0.35
    mb.box(-r, r, -r, r, 0.3, H, "MAT_Stone_Limestone", ("-z", "+z"))
    mb.box(-r - 0.02, r + 0.02, -r - 0.02, r + 0.02, 0, 0.3, "MAT_Stone_Granite", ("-z",))
    return mb


def mod_lobby_corner() -> MeshBuilder:
    mb = MeshBuilder()
    mb.box(0, DL, -DL, 0, 0.3, H, "MAT_Stone_Limestone", ("-x", "+y", "-z"))
    mb.box(0, DL + 0.02, -DL - 0.02, 0, 0, 0.3, "MAT_Stone_Granite", ("-x", "+y", "-z"))
    return mb


def _cornice(mb: MeshBuilder, x0, x1, corner=False) -> None:
    st = "MAT_Stone_Limestone"
    skip = ("+y", "-x") if corner else ("+y", "-x", "+x")
    if corner:
        mb.box(0, 0.32, -0.32, 0, 0, 0.12, st, skip)
        mb.box(0, 0.40, -0.40, 0, 0.12, 0.45, st, skip)
    else:
        mb.box(x0, x1, -0.32, 0, 0, 0.12, st, skip)
        mb.box(x0, x1, -0.40, 0, 0.12, 0.45, st, skip)


def mod_lobby_cornice() -> MeshBuilder:
    """Stone band capping the lobby; origin at the top of the lobby floor."""
    mb = MeshBuilder()
    _cornice(mb, -HW, HW)
    return mb


def mod_lobby_cornice_corner() -> MeshBuilder:
    mb = MeshBuilder()
    _cornice(mb, 0, 0, corner=True)
    return mb


def mod_parapet() -> MeshBuilder:
    """Roof parapet incl. the structural wall thickness (inner face visible from the roof)."""
    mb = MeshBuilder()
    mb.box(-HW, HW, -D, 0.2, 0, PARAPET_H, "MAT_Panel_Cream", ("-x", "+x", "-z", "+z"))
    mb.box(-HW, HW, -D - 0.03, 0.23, PARAPET_H, PARAPET_H + 0.06, "MAT_Metal_Frame", ("-x", "+x"))
    return mb


def mod_parapet_corner() -> MeshBuilder:
    mb = MeshBuilder()
    mb.box(0, D, -D, 0, 0, PARAPET_H, "MAT_Panel_Cream", ("-x", "+y", "-z", "+z"))
    mb.box(0, D + 0.03, -D - 0.03, 0, PARAPET_H, PARAPET_H + 0.06, "MAT_Metal_Frame", ("-x", "+y"))
    return mb


def mod_crown() -> MeshBuilder:
    """Open rooftop crown frame (half blades at the edges + beams)."""
    mb = MeshBuilder()
    m = "MAT_Panel_Cream"
    bw = 0.15
    mb.box(-HW, -HW + bw, -CROWN_D, 0, 0, CROWN_H, m, ("-x",))
    mb.box(HW - bw, HW, -CROWN_D, 0, 0, CROWN_H, m, ("+x",))
    mb.box(-HW + bw, HW - bw, -CROWN_D, 0, CROWN_H - 0.6, CROWN_H, m, ("-x", "+x"))
    mb.box(-HW + bw, HW - bw, -CROWN_D * 0.6, 0, 2.2, 2.4, m, ("-x", "+x"))
    return mb


def mod_crown_corner() -> MeshBuilder:
    mb = MeshBuilder()
    mb.box(0, CROWN_D, -CROWN_D, 0, 0, CROWN_H, "MAT_Panel_Cream", ("-x", "+y"))
    return mb


def mod_machine_room() -> MeshBuilder:
    """Rooftop elevator machine room, origin at base center."""
    mb = MeshBuilder()
    w, d, h = 5.6, 4.2, 3.5
    mb.box(-w / 2, w / 2, -d / 2, d / 2, 0, h, "MAT_Panel_Gray", ("-z", "+z"))
    mb.box(-w / 2 - 0.15, w / 2 + 0.15, -d / 2 - 0.15, d / 2 + 0.15, h, h + 0.2,
           "MAT_Concrete_Raw", ())
    # louver band and door on the front (-Y)
    for i in range(5):
        z = 2.2 + i * 0.18
        mb.box(-2.2, 0.6, -d / 2 - 0.08, -d / 2, z, z + 0.05, "MAT_Metal_Frame", ("+y",))
    mb.box(1.2, 2.2, -d / 2 - 0.04, -d / 2, 0, 2.2, "MAT_Metal_Frame", ("+y", "-z"))
    return mb


# ---------------------------------------------------------------- typical floor details
def _louver_blades(mb: MeshBuilder, x0, x1, z0, z1, pitch: float, y_front: float,
                   y_back: float, mat: str = "MAT_Metal_Dark") -> None:
    """Angled louver blades (front edge low) over a dark back plate at y_back."""
    mb.quad([(x0, y_back, z0), (x1, y_back, z0), (x1, y_back, z1), (x0, y_back, z1)], mat)
    n = max(1, int((z1 - z0) / pitch))
    step = (z1 - z0) / n
    rise = step * 0.8
    for i in range(n):
        za = z0 + step * i + step * 0.1
        top = [(x0, y_front, za), (x1, y_front, za), (x1, y_back + 0.01, za + rise),
               (x0, y_back + 0.01, za + rise)]
        mb.quad(top, mat)
        mb.quad(top[::-1], mat)  # underside, seen from below


def mod_window_bay() -> MeshBuilder:
    """Large window framed by a white surround: full-height fins stack into continuous
    vertical stripes (reference: window columns in the gray band) + ledge under the sill."""
    o = (-0.95, 0.95, 0.55, 2.6)
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0, H, -D, 0, "MAT_Panel_Cream", [o], reveal_to=-0.03)
    mb.window(*o, mullions=(-0.95 + 1.9 / 3, 0.95 - 1.9 / 3), transoms=(2.1,), sill=False)
    t = "MAT_Trim_White"
    fy = -D - 0.12
    for x0, x1 in ((-1.22, -0.95), (0.95, 1.22)):
        mb.box(x0, x1, fy, -D, 0, H, t, ("+y", "-z", "+z"))
    mb.box(-0.95, 0.95, fy, -D, 0.4, 0.55, t, ("+y", "-x", "+x"))
    mb.box(-0.95, 0.95, fy + 0.04, -D, 2.6, 2.7, t, ("+y", "-x", "+x"))
    return mb


def mod_ac_louver() -> MeshBuilder:
    """Outdoor AC unit room (실외기실): tall louvered opening with a dark grille. Stacks
    floor over floor into the dark vertical strip seen at band edges in the reference."""
    o = (-0.8, 0.8, 0.12, 2.75)
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0, H, -D, 0, "MAT_Panel_Cream", [o], reveal_to=-0.02)
    m = "MAT_Metal_Dark"
    f = 0.05
    nb = ("+y",)
    mb.box(o[0], o[0] + f, -0.12, -0.02, o[2], o[3], m, nb)
    mb.box(o[1] - f, o[1], -0.12, -0.02, o[2], o[3], m, nb)
    mb.box(o[0] + f, o[1] - f, -0.12, -0.02, o[2], o[2] + f, m, nb)
    mb.box(o[0] + f, o[1] - f, -0.12, -0.02, o[3] - f, o[3], m, nb)
    mb.box(-0.02, 0.02, -0.11, -0.02, o[2] + f, o[3] - f, m, nb)  # centre stile
    _louver_blades(mb, o[0] + f, o[1] - f, o[2] + f, o[3] - f, 0.14, -0.10, -0.02)
    return mb


def mod_band_joint() -> MeshBuilder:
    """Dark reveal strip marking a colour-band change on a module joint (thinner than the
    pilaster). Origin = floor level on the joint line, one floor tall."""
    mb = MeshBuilder()
    mb.box(-0.035, 0.035, -D - 0.008, -D, 0, H, "MAT_Metal_Dark", ("+y", "-z", "+z"))
    return mb


# ---------------------------------------------------------------- podium (floor above lobby)
# The reference keeps 2 storeys in limestone: the lobby and the floor above it. The podium
# floor has punched windows with deep reveals, loggias with glass rails and a cantilevered
# stone box; the stone cornice goes on top of the podium, not the lobby.
POD_D = 1.2       # loggia / portal depth
OVER_D = 1.4      # cantilever depth


def mod_podium_wall() -> MeshBuilder:
    """Stone wall with a shadow reglet at its base (the lobby/podium floor line)."""
    mb = MeshBuilder()
    st = "MAT_Stone_Limestone"
    mb.box(-HW, HW, -DL, 0, 0.06, H, st, ("+y", "-x", "+x"))
    mb.box(-HW, HW, -DL + 0.03, 0, 0, 0.06, "MAT_Metal_Dark", ("+y", "-x", "+x", "-z", "+z"))
    return mb


def mod_podium_window() -> MeshBuilder:
    """Punched window in the stone with a deep reveal and a projecting stone sill."""
    o = (-0.9, 0.9, 0.7, 2.45)
    mb = MeshBuilder()
    st = "MAT_Stone_Limestone"
    mb.skin(-HW, HW, 0.06, H, -DL, 0, st, [o], reveal_to=-0.03, sides=("+z",))
    mb.box(-HW, HW, -DL + 0.03, 0, 0, 0.06, "MAT_Metal_Dark", ("+y", "-x", "+x", "-z", "+z"))
    mb.window(*o, mullions=(0.0,), transoms=(2.05,), sill=False)
    mb.box(o[0] - 0.05, o[1] + 0.05, -DL - 0.06, -0.03, o[2] - 0.06, o[2], st, ("+y",))
    return mb


def mod_podium_terrace() -> MeshBuilder:
    """Loggia: stone frame projecting POD_D with a frameless glass rail at the front and
    full-height glazing at the back plane. Half piers at the edges; neighbours complete."""
    mb = MeshBuilder()
    st = "MAT_Stone_Limestone"
    y0 = -POD_D
    for x0, x1 in ((-HW, -HW + 0.2), (HW - 0.2, HW)):
        mb.box(x0, x1, y0, 0, 0, H, st, ("+y",))
    mb.box(-HW + 0.2, HW - 0.2, y0, 0, 2.6, H, st, ("+y", "-x", "+x", "-z"))
    mb.quad([(-HW + 0.2, 0, 2.6), (HW - 0.2, 0, 2.6), (HW - 0.2, y0, 2.6),
             (-HW + 0.2, y0, 2.6)], "MAT_Metal_Dark")  # dark soffit
    mb.box(-0.08, 0.08, y0 * 0.5 - 0.08, y0 * 0.5 + 0.08, 2.595, 2.6, "MAT_Light_Downlight",
           ("+x", "-x", "+y", "-y", "+z"))
    mb.box(-HW + 0.2, HW - 0.2, y0, 0, 0, 0.15, st, ("+y", "-x", "+x"))  # terrace slab
    # Glass rail: base shoe, glass (both sides), cap rail
    ry = y0 + 0.08
    m = "MAT_Metal_Frame"
    mb.box(-HW + 0.2, HW - 0.2, ry - 0.04, ry + 0.04, 0.15, 0.24, m, ("-x", "+x", "-z"))
    glass = [(-HW + 0.2, ry, 0.24), (HW - 0.2, ry, 0.24), (HW - 0.2, ry, 1.15),
             (-HW + 0.2, ry, 1.15)]
    mb.quad(glass, "MAT_Glass_Rail")
    mb.quad(glass[::-1], "MAT_Glass_Rail")
    mb.box(-HW + 0.2, HW - 0.2, ry - 0.03, ry + 0.03, 1.15, 1.2, m, ("-x", "+x"))
    mb.window(-HW + 0.2, HW - 0.2, 0.15, 2.6, mullions=(-0.6, 0.0, 0.6), transoms=(2.25,),
              sill=False)
    return mb


def mod_podium_overhang() -> MeshBuilder:
    """Cantilevered stone box (one floor tall, projecting OVER_D) with a dark soffit and
    downlights underneath. Put it over the entrance portal or a pilotis bay."""
    mb = MeshBuilder()
    st = "MAT_Stone_Limestone"
    y0 = -OVER_D
    mb.box(-HW, HW, y0, 0, 0, H, st, ("+y", "-z"))
    mb.quad([(-HW, 0, 0), (HW, 0, 0), (HW, y0, 0), (-HW, y0, 0)], "MAT_Metal_Dark")
    for x in (-0.7, 0.7):
        mb.box(x - 0.08, x + 0.08, y0 * 0.5 - 0.08, y0 * 0.5 + 0.08, -0.003, 0,
               "MAT_Light_Downlight", ("+x", "-x", "+y", "-y", "+z"))
    # Shadow reveal between the box and the floor above
    mb.box(-HW, HW, y0 + 0.03, -DL, H - 0.05, H, "MAT_Metal_Dark", ("+y", "-x", "+x", "-z"))
    return mb


# ---------------------------------------------------------------- lobby details
# Clear opening of the entrance portal. Must fit the core lobby door (BuildingPlanDB core wall
# opening "ground": 2.52 m wide, Balance.DOOR_HEIGHT = 2.625 m) so the game can put the portal
# over that door without covering it.
PORTAL_CLEAR_HW = 1.27
PORTAL_SOFFIT = 2.7


def mod_lobby_entrance_portal() -> MeshBuilder:
    """Residents' main entrance (공동현관) frame: dark metal portal box projecting POD_D,
    slatted fascia with a blank sign plate, soffit downlights, intercom on the left jamb,
    granite threshold, stone header. No doors: the opening stays clear (doors are a separate
    module) so the game can use it over the core lobby door."""
    mb = MeshBuilder()
    st = "MAT_Stone_Limestone"
    dk = "MAT_Metal_Dark"
    xc = PORTAL_CLEAR_HW
    y0 = -POD_D
    zs = PORTAL_SOFFIT
    mb.box(-HW, HW, -DL, 0, 3.0, H, st, ("+y", "-x", "+x"))
    for a, b in ((-HW, -xc), (xc, HW)):
        mb.box(a, b, y0, 0, 0, zs, dk, ("+y", "-z", "+z"))
    mb.box(-HW, HW, y0, 0, zs, 3.0, dk, ("+y",))  # fascia; -z face between the fins = soffit
    # Fascia: horizontal slats on the right, blank sign plate on the left
    for z in (2.74, 2.83, 2.92):
        mb.box(-0.1, HW - 0.08, y0 - 0.03, y0, z, z + 0.05, "MAT_Metal_Frame", ("+y",))
    mb.box(-HW + 0.15, -0.25, y0 - 0.015, y0, 2.76, 2.96, "MAT_Sign_Blank", ("+y",))
    for x in (-0.6, 0.6):
        mb.box(x - 0.08, x + 0.08, y0 * 0.5 - 0.08, y0 * 0.5 + 0.08, zs - 0.005, zs,
               "MAT_Light_Downlight", ("+x", "-x", "+y", "-y", "+z"))
    mb.box(-xc, xc, y0, 0, 0, 0.02, "MAT_Stone_Granite", ("+y", "-z", "-x", "+x"))
    # Intercom / keypad on the inner face of the left fin
    mb.box(-xc, -xc + 0.05, -0.85, -0.65, 1.15, 1.55, "MAT_Metal_Frame", ("-x",))
    mb.box(-xc + 0.05, -xc + 0.052, -0.82, -0.68, 1.36, 1.5, "MAT_Glass_Window", ("-x",))
    return mb


def mod_lobby_portal_doors() -> MeshBuilder:
    """Sliding glass doors + sidelights + transom filling the portal opening (back plane).
    Separate from the portal so a scene can leave the entrance open."""
    mb = MeshBuilder()
    xc = PORTAL_CLEAR_HW
    mb.window(-xc, xc, 0.0, PORTAL_SOFFIT, mullions=(-0.64, 0.0, 0.64), transoms=(2.3,),
              y_face=-0.12, sill=False)
    for x in (-0.07, 0.07):
        mb.box(x - 0.015, x + 0.015, -0.16, -0.10, 0.9, 1.6, "MAT_Metal_Frame", ("+y",))
    return mb


def mod_lobby_louver() -> MeshBuilder:
    """Stone wall with a tall dark louver grille (parking / plant room intake)."""
    o = (-1.0, 1.0, 0.9, 2.75)
    mb = MeshBuilder()
    mb.skin(-HW, HW, 0.3, H, -DL, 0, "MAT_Stone_Limestone", [o], reveal_to=-0.03,
            sides=("-z", "+z"))
    mb.box(-HW, HW, -DL - 0.02, 0, 0, 0.3, "MAT_Stone_Granite", ("+y", "-x", "+x", "-z"))
    _louver_blades(mb, o[0], o[1], o[2], o[3], 0.12, -0.12, -0.03)
    return mb


# name -> (builder, collection key, preview material slot override allowed)
MODULES = {
    "SM_Apt_Facade_Wall_2p8m": (lambda: mod_wall(W, "MAT_Panel_Cream"), "Facade"),
    "SM_Apt_Facade_Wall_1p4m": (lambda: mod_wall(W / 2, "MAT_Panel_Cream"), "Facade"),
    "SM_Apt_Facade_WindowLarge_2p8m": (mod_window_large, "Facade"),
    "SM_Apt_Facade_WindowDouble_2p8m": (mod_window_double, "Facade"),
    "SM_Apt_Facade_WindowSmall_2p8m": (mod_window_small, "Facade"),
    "SM_Apt_Facade_WindowSmallVent_2p8m": (mod_window_small_vent, "Facade"),
    "SM_Apt_Facade_Vent_2p8m": (mod_vent, "Facade"),
    "SM_Apt_Facade_Corner": (lambda: mod_corner(D, H, "MAT_Panel_Cream"), "Facade"),
    "SM_Apt_Facade_Pilaster": (mod_pilaster, "Facade"),
    "SM_Apt_Facade_WindowBay_2p8m": (mod_window_bay, "Facade"),
    "SM_Apt_Facade_ACLouver_2p8m": (mod_ac_louver, "Facade"),
    "SM_Apt_Facade_BandJoint": (mod_band_joint, "Facade"),
    "SM_Apt_Podium_Wall_2p8m": (mod_podium_wall, "Podium"),
    "SM_Apt_Podium_Window_2p8m": (mod_podium_window, "Podium"),
    "SM_Apt_Podium_Terrace_2p8m": (mod_podium_terrace, "Podium"),
    "SM_Apt_Podium_Overhang_2p8m": (mod_podium_overhang, "Podium"),
    "SM_Apt_Lobby_Wall_2p8m": (mod_lobby_wall, "Lobby"),
    "SM_Apt_Lobby_Storefront_2p8m": (mod_lobby_storefront, "Lobby"),
    "SM_Apt_Lobby_Entrance_2p8m": (mod_lobby_entrance, "Lobby"),
    "SM_Apt_Lobby_EntrancePortal_2p8m": (mod_lobby_entrance_portal, "Lobby"),
    "SM_Apt_Lobby_PortalDoors_2p54m": (mod_lobby_portal_doors, "Lobby"),
    "SM_Apt_Lobby_Louver_2p8m": (mod_lobby_louver, "Lobby"),
    "SM_Apt_Lobby_Column": (mod_lobby_column, "Lobby"),
    "SM_Apt_Lobby_Corner": (mod_lobby_corner, "Lobby"),
    "SM_Apt_Lobby_Cornice_2p8m": (mod_lobby_cornice, "Lobby"),
    "SM_Apt_Lobby_Cornice_Corner": (mod_lobby_cornice_corner, "Lobby"),
    "SM_Apt_Roof_Parapet_2p8m": (mod_parapet, "Roof"),
    "SM_Apt_Roof_Parapet_Corner": (mod_parapet_corner, "Roof"),
    "SM_Apt_Roof_Crown_2p8m": (mod_crown, "Roof"),
    "SM_Apt_Roof_Crown_Corner": (mod_crown_corner, "Roof"),
    "SM_Apt_Roof_MachineRoom": (mod_machine_room, "Roof"),
}


# ---------------------------------------------------------------- scene
def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def build_kit() -> dict[str, bpy.types.Object]:
    root = new_collection("COL_ApartmentKit", bpy.context.scene.collection)
    keys = ("Facade", "Podium", "Lobby", "Roof")
    cols = {k: new_collection("COL_Kit_" + k, root) for k in keys}
    for name in MATERIALS:
        build_material(name)
    for c in cols.values():
        c.hide_render = True  # kit shelf: viewport only
    objs: dict[str, bpy.types.Object] = {}
    row_x = {k: 0.0 for k in keys}
    row_y = {k: 8.0 * i for i, k in enumerate(keys)}
    for name, (fn, key) in MODULES.items():
        obj = make_object(name, fn(), cols[key])
        obj.location = (row_x[key], row_y[key] + 40.0, 0.0)  # kit shelf, away from preview
        row_x[key] += 4.5 if "MachineRoom" not in name else 7.0
        objs[name] = obj
    return objs


def place(src: bpy.types.Object, col, loc, rot_z: float = 0.0, panel_mat: str | None = None):
    obj = src.copy()  # linked duplicate (shares mesh)
    obj.location = loc
    obj.rotation_euler = (0.0, 0.0, rot_z)
    col.objects.link(obj)
    if panel_mat:
        for slot in obj.material_slots:
            if slot.material and slot.material.name.startswith("MAT_Panel_"):
                slot.link = "OBJECT"
                slot.material = bpy.data.materials[panel_mat]
    return obj


def build_preview(objs: dict[str, bpy.types.Object], floors: int = 20) -> None:
    """Reference-like tower facade for review renders (not exported).
    Floor 0 = lobby, floor 1 = stone podium, cornice on top of the podium, panels above."""
    col = new_collection("COL_Preview", bpy.context.scene.collection)
    cols_front = 8
    half = cols_front * W / 2
    band = ["MAT_Panel_DarkBrown", "MAT_Panel_Brown", "MAT_Panel_Brown", "MAT_Panel_Gray",
            "MAT_Panel_LightGray", "MAT_Panel_Cream", "MAT_Panel_Cream", "MAT_Panel_Cream"]
    pattern = ["SM_Apt_Facade_ACLouver_2p8m", "SM_Apt_Facade_WindowLarge_2p8m",
               "SM_Apt_Facade_WindowDouble_2p8m", "SM_Apt_Facade_WindowBay_2p8m",
               "SM_Apt_Facade_WindowSmallVent_2p8m", "SM_Apt_Facade_WindowDouble_2p8m",
               "SM_Apt_Facade_WindowSmall_2p8m", "SM_Apt_Facade_Vent_2p8m"]
    lobby = ["SM_Apt_Lobby_Wall_2p8m", "SM_Apt_Lobby_Storefront_2p8m",
             "SM_Apt_Lobby_Storefront_2p8m", "SM_Apt_Lobby_EntrancePortal_2p8m",
             "SM_Apt_Lobby_Storefront_2p8m", "SM_Apt_Lobby_Louver_2p8m",
             "SM_Apt_Lobby_Wall_2p8m", "SM_Apt_Lobby_Wall_2p8m"]
    podium = ["SM_Apt_Podium_Window_2p8m", "SM_Apt_Podium_Terrace_2p8m",
              "SM_Apt_Podium_Terrace_2p8m", "SM_Apt_Podium_Overhang_2p8m",
              "SM_Apt_Podium_Terrace_2p8m", "SM_Apt_Podium_Window_2p8m",
              "SM_Apt_Podium_Wall_2p8m", "SM_Apt_Podium_Window_2p8m"]
    side_cols = 4
    side_band = ["MAT_Panel_Cream", "MAT_Panel_Gray", "MAT_Panel_Gray", "MAT_Panel_DarkBrown"]
    side_pattern = ["SM_Apt_Facade_WindowSmallVent_2p8m", "SM_Apt_Facade_WindowLarge_2p8m",
                    "SM_Apt_Facade_WindowDouble_2p8m", "SM_Apt_Facade_WindowSmall_2p8m"]
    side_lobby = ["SM_Apt_Lobby_Wall_2p8m", "SM_Apt_Lobby_Louver_2p8m",
                  "SM_Apt_Lobby_Wall_2p8m", "SM_Apt_Lobby_Wall_2p8m"]
    side_podium = ["SM_Apt_Podium_Window_2p8m", "SM_Apt_Podium_Wall_2p8m",
                   "SM_Apt_Podium_Window_2p8m", "SM_Apt_Podium_Wall_2p8m"]
    top = (floors + 1) * H
    rot_side = math.pi / 2
    for c in range(cols_front):
        x = -half + W * (c + 0.5)
        place(objs[lobby[c]], col, (x, 0, 0))
        if lobby[c] == "SM_Apt_Lobby_EntrancePortal_2p8m":
            place(objs["SM_Apt_Lobby_PortalDoors_2p54m"], col, (x, 0, 0))
        place(objs[podium[c]], col, (x, 0, H))
        place(objs["SM_Apt_Lobby_Cornice_2p8m"], col, (x, 0, 2 * H))
        for f in range(2, floors + 1):
            name = pattern[c]
            if c in (2, 5) and f % 3 == 0:  # vary window sizes inside a band
                name = "SM_Apt_Facade_WindowLarge_2p8m"
            place(objs[name], col, (x, 0, f * H), panel_mat=band[c])
        place(objs["SM_Apt_Roof_Parapet_2p8m"], col, (x, 0, top), panel_mat=band[c])
        if 2 <= c <= 5:
            place(objs["SM_Apt_Roof_Crown_2p8m"], col, (x, 0, top + PARAPET_H + 0.06))
    for c in range(side_cols):
        y = W * (c + 0.5)
        place(objs[side_lobby[c]], col, (half, y, 0), rot_side)
        place(objs[side_podium[c]], col, (half, y, H), rot_side)
        place(objs["SM_Apt_Lobby_Cornice_2p8m"], col, (half, y, 2 * H), rot_side)
        for f in range(2, floors + 1):
            place(objs[side_pattern[c]], col, (half, y, f * H), rot_side, side_band[c])
        place(objs["SM_Apt_Roof_Parapet_2p8m"], col, (half, y, top), rot_side, side_band[c])
    place(objs["SM_Apt_Lobby_Corner"], col, (half, 0, 0))
    place(objs["SM_Apt_Lobby_Corner"], col, (half, 0, H))
    place(objs["SM_Apt_Lobby_Cornice_Corner"], col, (half, 0, 2 * H))
    for f in range(2, floors + 1):
        place(objs["SM_Apt_Facade_Corner"], col, (half, 0, f * H), panel_mat="MAT_Panel_Cream")
    place(objs["SM_Apt_Roof_Parapet_Corner"], col, (half, 0, top))
    for c in range(1, cols_front):
        if band[c] != band[c - 1]:
            # A rib where the tone jumps most (brown -> gray), dark reveals elsewhere.
            joint = "SM_Apt_Facade_Pilaster" if c == 3 else "SM_Apt_Facade_BandJoint"
            x = -half + W * c
            for f in range(2, floors + 1):
                place(objs[joint], col, (x, 0, f * H), panel_mat=band[c])
    place(objs["SM_Apt_Roof_MachineRoom"], col, (0, W * side_cols / 2, top))

    # Massing stand-in for the building body (roof slab + hidden walls) so the
    # preview reads as a solid tower.
    mb = MeshBuilder()
    mb.box(-half, half, 0, W * side_cols, 0, top, "MAT_Concrete_Raw", ("-y", "+x"))
    body = make_object("PRV_TowerBody", mb, col)
    body.location = (0, 0, 0)
    ground = MeshBuilder()
    ground.quad([(-120, -120, -0.01), (120, -120, -0.01), (120, 120, -0.01), (-120, 120, -0.01)],
                "MAT_Concrete_Raw")
    make_object("PRV_Ground", ground, col)


def setup_preview_render(floors: int = 20) -> None:
    scene = bpy.context.scene
    col = new_collection("COL_Cameras", scene.collection)
    lcol = new_collection("COL_Lights", scene.collection)
    top = (floors + 1) * H
    cam_data = bpy.data.cameras.new("CAM_Preview_Street")
    cam_data.lens = 17
    cam = bpy.data.objects.new("CAM_Preview_Street", cam_data)
    col.objects.link(cam)
    cam.location = (19.0, -24.0, 1.7)
    target = bpy.data.objects.new("EMPTY_CamTarget_Street", None)
    target.location = (-1.0, 3.0, top * 0.33)
    col.objects.link(target)
    con = cam.constraints.new("TRACK_TO")
    con.target = target
    con.track_axis = "TRACK_NEGATIVE_Z"
    con.up_axis = "UP_Y"
    scene.camera = cam

    # Close-up of the lobby + podium (entrance portal, loggias, cantilever)
    close_data = bpy.data.cameras.new("CAM_Preview_Podium")
    close_data.lens = 22
    close = bpy.data.objects.new("CAM_Preview_Podium", close_data)
    col.objects.link(close)
    close.location = (9.0, -13.0, 1.6)
    close_target = bpy.data.objects.new("EMPTY_CamTarget_Podium", None)
    close_target.location = (-1.5, 0.0, 4.2)
    col.objects.link(close_target)
    con = close.constraints.new("TRACK_TO")
    con.target = close_target
    con.track_axis = "TRACK_NEGATIVE_Z"
    con.up_axis = "UP_Y"

    sun_data = bpy.data.lights.new("LGT_Sun", "SUN")
    sun_data.energy = 2.2
    sun_data.angle = math.radians(1.5)
    sun = bpy.data.objects.new("LGT_Sun", sun_data)
    sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    lcol.objects.link(sun)

    world = bpy.data.worlds.new("WLD_Preview")
    scene.world = world
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    sky = nt.nodes.new("ShaderNodeTexSky")
    try:
        sky.sun_elevation = math.radians(40)
        sky.sun_rotation = math.radians(145)
    except AttributeError:
        pass
    nt.links.new(sky.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.18

    scene.render.resolution_x = 1280
    scene.render.resolution_y = 960
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = -0.4
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True


def render_preview(path: str) -> None:
    """Street view to <path>, lobby/podium close-up to <path stem>_podium.png."""
    scene = bpy.context.scene
    scene.render.image_settings.file_format = "PNG"
    stem, ext = os.path.splitext(path)
    for cam, out in (("CAM_Preview_Street", path), ("CAM_Preview_Podium", stem + "_podium" + ext)):
        scene.camera = bpy.data.objects[cam]
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        print("[kit] preview ->", out)
    scene.camera = bpy.data.objects["CAM_Preview_Street"]


def export_glb(objs: dict[str, bpy.types.Object]) -> str:
    os.makedirs(DIR_MODEL, exist_ok=True)
    path = os.path.join(DIR_MODEL, "apartment_kit.glb")
    saved = {n: tuple(o.location) for n, o in objs.items()}
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs.values():
        o.location = (0.0, 0.0, 0.0)
        o.select_set(True)
    bpy.context.view_layer.objects.active = next(iter(objs.values()))
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_apply=True,
        export_yup=True, export_image_format="NONE", export_cameras=False,
        export_lights=False, export_extras=False, export_animations=False)
    for n, o in objs.items():
        o.location = saved[n]
    print("[kit] glb ->", path)
    return path


def report(objs: dict[str, bpy.types.Object]) -> None:
    total = 0
    for name, o in objs.items():
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        print("[kit] %-38s tris=%5d mats=%s" % (name, tris, [m.name for m in o.data.materials]))
    print("[kit] modules=%d total_tris=%d" % (len(objs), total))


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    size = int(argv[argv.index("--size") + 1]) if "--size" in argv else 2048
    preview = argv[argv.index("--preview") + 1] if "--preview" in argv else None

    reset_scene()
    if "--skip-textures" not in argv or not os.path.exists(tex_path("Concrete", "BC")):
        write_textures(size)
    write_godot_materials()
    objs = build_kit()
    report(objs)
    export_glb(objs)
    build_preview(objs)
    setup_preview_render()
    os.makedirs(DIR_SOURCE, exist_ok=True)
    gdignore = os.path.join(DIR_SOURCE, ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "w").close()
    bpy.context.preferences.filepaths.save_version = 0  # no .blend1 backups in the repo
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DIR_SOURCE, "apartment_kit.blend"),
                                relative_remap=True, compress=True)
    if preview:
        render_preview(preview)


if __name__ == "__main__":
    main()
