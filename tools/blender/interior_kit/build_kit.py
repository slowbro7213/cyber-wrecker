"""Build the apartment interior kit: tiling surface textures, Godot surface materials for the
code-built pieces (assets/shader/interior_surface.gdshader) and a small prop kit.

Run from the project root (Blender 5.1+):
    blender --background --factory-startup --python tools/blender/interior_kit/build_kit.py
    ... -- --skip-textures          reuse existing PNGs
    ... -- --preview <out.png>      render the prop shelf

Outputs (regenerated every run, do not hand edit):
    assets/textures/interior/T_<Set>_{BC,N,ORM}.png, T_{Cracks,GrimeMacro}_Mask.png
    assets/materials/interior/MAT_Int_*.tres     surface ShaderMaterials (+ _Damaged) and prop materials
    assets/models/interior/interior_props.glb    props, no embedded images
    assets/models/interior/source/interior_props.blend
After a Godot import run tools/blender/common/godot_import.py (see AGENTS.md section 9).

Prop conventions: 1 unit = 1 m, Blender Z up. Wall-mounted props: origin at the bottom
centre of the back plane (local y = 0 on the wall face), extending to -Y (Godot +Z).
Ceiling-hung props: origin on the ceiling plane, hanging down. Floor props: origin at the
base centre.
"""

from __future__ import annotations

import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
for p in (HERE, os.path.join(HERE, "..", "common")):
    if p not in sys.path:
        sys.path.insert(0, p)
import bl_image  # noqa: E402
import interior_tex as itex  # noqa: E402
import meshkit  # noqa: E402
from meshkit import MeshBuilder, new_collection, srgb_to_linear  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
SET = "interior"
DIR_TEX = os.path.join(ROOT, "assets", "textures", SET)
DIR_MAT = os.path.join(ROOT, "assets", "materials", SET)
DIR_MODEL = os.path.join(ROOT, "assets", "models", SET)
DIR_SOURCE = os.path.join(DIR_MODEL, "source")
RES_TEX = "res://assets/textures/%s" % SET
RES_SHADER = "res://assets/shader/interior_surface.gdshader"
H = itex.FLOOR_HEIGHT
DAMAGED = 0.65  # crack reveal for the *_Damaged surface variants


def tile(tex: str) -> tuple[float, float]:
    return itex.TEXTURE_SETS[tex][1]


def tex_path(tex: str, kind: str) -> str:
    return os.path.join(DIR_TEX, "T_%s_%s.png" % (tex, kind))


def write_textures(scale: float) -> None:
    for name, (fn, _tile, size) in itex.TEXTURE_SETS.items():
        bl_image.write_maps(fn(int(size * scale)), DIR_TEX, name)
        print("[int] texture set %s (%d px)" % (name, int(size * scale)))


# ---------------------------------------------------------------- Godot surface materials
class Tex:
    def __init__(self, name: str, kind: str) -> None:
        self.path = "%s/T_%s_%s.png" % (RES_TEX, name, kind)


class Col:
    def __init__(self, *rgb: float) -> None:
        self.rgb = rgb


def side(tex: str, tint=(1.0, 1.0, 1.0)) -> dict:
    return {"side_albedo": Tex(tex, "BC"), "side_normal": Tex(tex, "N"), "side_orm": Tex(tex, "ORM"),
            "side_tile": tile(tex), "side_tint": Col(*tint)}


def face(prefix: str, tex: str, tint=(1.0, 1.0, 1.0)) -> dict:
    return {prefix + "_albedo": Tex(tex, "BC"), prefix + "_normal": Tex(tex, "N"),
            prefix + "_orm": Tex(tex, "ORM"), prefix + "_tile": tile(tex), prefix + "_tint": Col(*tint)}


def dado(upper, lower, line, height=1.1, baseboard=0.1, board=(0.15, 0.15, 0.16)) -> dict:
    return {"side_tint": Col(*upper), "dado_enabled": True, "dado_tint": Col(*lower),
            "dado_line_color": Col(*line), "dado_height": height, "baseboard_height": baseboard,
            "baseboard_color": Col(*board)}


COMMON = {"floor_height": H, "grime_map": Tex("GrimeMacro", "Mask"), "grime_scale": 8.0,
          "crack_map": Tex("Cracks", "Mask"), "crack_scale": tile("Cracks")[0]}

# name -> shader parameters. Surfaces for Building pieces: wall / ceiling(slab) / door.
SURFACES = {
    # Corridors / core: two-tone paint, grey dado (reference: old corridor apartments)
    "MAT_Int_Wall_Plaster": {**side("PlasterPaint"),
                             **dado((0.84, 0.88, 0.90), (0.55, 0.57, 0.59), (0.30, 0.34, 0.40))},
    "MAT_Int_Wall_PlasterMint": {**side("PlasterPaint"),
                                 **dado((0.80, 0.89, 0.85), (0.50, 0.62, 0.58), (0.28, 0.36, 0.34))},
    # Inside the units: old wallpaper with a wood baseboard
    "MAT_Int_Wall_Wallpaper": {**side("Wallpaper"), "baseboard_height": 0.08,
                               "baseboard_color": Col(0.30, 0.21, 0.14)},
    "MAT_Int_Wall_Concrete": {**side("ConcreteFloor")},
    # Slabs: top = floor of the storey above, bottom = ceiling of this storey, side = cut edge
    "MAT_Int_Slab_Unit": {**side("ConcreteFloor"), "top_bottom_enabled": True,
                          **face("top", "VinylJangpan"), **face("bottom", "CeilingTile", (0.97, 0.96, 0.93))},
    "MAT_Int_Slab_Corridor": {**side("ConcreteFloor"), "top_bottom_enabled": True,
                              **face("top", "ConcreteFloor"), **face("bottom", "CeilingTile")},
    "MAT_Int_Floor_Terrazzo": {**side("Terrazzo"), "top_bottom_enabled": True,
                               **face("top", "Terrazzo"), **face("bottom", "CeilingTile")},
    "MAT_Int_Door_Steel": {**side("SteelPaint", (0.44, 0.52, 0.58)), "grime_strength": 0.15},
    # Bare shell: finishes stripped (or never applied) and aged. Alpha of BareWall = leftover
    # gypsum / skim, tinted by side_tint.
    "MAT_Int_Bare_Wall": {**side("BareWall", (0.94, 0.93, 0.90)), "grime_strength": 0.3},
    "MAT_Int_Bare_Concrete": {**side("ExposedConcrete"), "grime_strength": 0.25},
    "MAT_Int_Bare_Slab": {**side("ExposedConcrete"), "top_bottom_enabled": True, "grime_strength": 0.25,
                          **face("top", "BareScreed"), **face("bottom", "BareSoffit")},
}
DAMAGEABLE = ["MAT_Int_Wall_Plaster", "MAT_Int_Wall_PlasterMint", "MAT_Int_Wall_Wallpaper",
              "MAT_Int_Wall_Concrete", "MAT_Int_Slab_Unit", "MAT_Int_Slab_Corridor",
              "MAT_Int_Floor_Terrazzo", "MAT_Int_Door_Steel",
              "MAT_Int_Bare_Wall", "MAT_Int_Bare_Concrete", "MAT_Int_Bare_Slab"]

# Props / flat materials: name -> (texture set or None, tint sRGB, roughness, metallic, emission)
FLAT = {
    "MAT_Int_Glass_Dirty": (None, (0.30, 0.36, 0.38), 0.3, 0.0, None),
    "MAT_Int_Pipe_Blue": (None, (0.14, 0.32, 0.62), 0.55, 0.0, None),
    "MAT_Int_Conduit": (None, (0.55, 0.55, 0.53), 0.45, 0.4, None),
    "MAT_Int_Cable": (None, (0.07, 0.07, 0.07), 0.5, 0.0, None),
    "MAT_Int_Rail_Dark": (None, (0.11, 0.09, 0.08), 0.35, 0.0, None),
    "MAT_Int_Paint_Red": (None, (0.62, 0.06, 0.05), 0.4, 0.0, None),
    "MAT_Int_Light_Housing": (None, (0.82, 0.82, 0.80), 0.5, 0.0, None),
    "MAT_Int_Light_Tube": (None, (0.92, 0.97, 1.0), 0.3, 0.0, (0.88, 0.96, 1.0, 2.5)),
    "MAT_Int_Metal_Painted": ("SteelPaint", (0.62, 0.60, 0.55), 1.0, 1.0, None),
    "MAT_Int_Pipe_Red": (None, (0.55, 0.07, 0.06), 0.45, 0.0, None),
    "MAT_Int_Galvanized": (None, (0.72, 0.73, 0.74), 0.5, 0.35, None),
    "MAT_Int_Cable_Green": (None, (0.16, 0.40, 0.20), 0.5, 0.0, None),
    "MAT_Int_Outlet": (None, (0.86, 0.85, 0.82), 0.4, 0.0, None),
}


def _fmt(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return "%g" % v
    if isinstance(v, tuple):
        return "Vector2(%g, %g)" % v
    if isinstance(v, Col):
        return "Color(%.3f, %.3f, %.3f, 1)" % v.rgb
    raise TypeError(v)


def write_shader_material(name: str, params: dict) -> None:
    ext = ['[ext_resource type="Shader" path="%s" id="1_shader"]' % RES_SHADER]
    ids: dict[str, str] = {}
    lines = ["[resource]", 'resource_name = "%s"' % name, 'shader = ExtResource("1_shader")']
    for key in sorted(params):
        val = params[key]
        if isinstance(val, Tex):
            if val.path not in ids:
                ids[val.path] = "%d_tex" % (len(ids) + 2)
                ext.append('[ext_resource type="Texture2D" path="%s" id="%s"]' % (val.path, ids[val.path]))
            lines.append('shader_parameter/%s = ExtResource("%s")' % (key, ids[val.path]))
        else:
            lines.append("shader_parameter/%s = %s" % (key, _fmt(val)))
    text = '[gd_resource type="ShaderMaterial" format=3]\n\n' + "\n".join(ext) + "\n\n" + \
        "\n".join(lines) + "\n"
    with open(os.path.join(DIR_MAT, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def write_flat_material(name: str) -> None:
    tex, tint, rough, metal, emit = FLAT[name]
    color = "Color(%.3f, %.3f, %.3f, 1)" % tint
    if tex:
        lines = ['[gd_resource type="ORMMaterial3D" format=3]', ""]
        for i, kind in enumerate(("BC", "ORM", "N"), 1):
            lines.append('[ext_resource type="Texture2D" path="%s/T_%s_%s.png" id="%d_%s"]'
                         % (RES_TEX, tex, kind, i, kind.lower()))
        lines += ["", "[resource]", 'resource_name = "%s"' % name, "albedo_color = " + color,
                  'albedo_texture = ExtResource("1_bc")', "metallic = %g" % metal,
                  "roughness = %g" % rough, 'orm_texture = ExtResource("2_orm")',
                  "normal_enabled = true", 'normal_texture = ExtResource("3_n")', "ao_enabled = true"]
    else:
        lines = ['[gd_resource type="StandardMaterial3D" format=3]', "", "[resource]",
                 'resource_name = "%s"' % name, "albedo_color = " + color,
                 "metallic = %g" % metal, "roughness = %g" % rough]
        if emit:
            lines += ["emission_enabled = true", "emission = Color(%.3f, %.3f, %.3f, 1)" % emit[:3],
                      "emission_energy_multiplier = %g" % emit[3]]
    with open(os.path.join(DIR_MAT, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def write_godot_materials() -> None:
    os.makedirs(DIR_MAT, exist_ok=True)
    for name, params in SURFACES.items():
        write_shader_material(name, {**COMMON, **params})
        if name in DAMAGEABLE:
            write_shader_material(name + "_Damaged", {**COMMON, **params, "damage": DAMAGED})
    for name in FLAT:
        write_flat_material(name)


# ---------------------------------------------------------------- Blender preview materials
def build_blender_material(name: str) -> bpy.types.Material:
    tex, tint, rough, metal, emit = FLAT[name]
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    lin = tuple(srgb_to_linear(c) for c in tint) + (1.0,)
    bsdf.inputs["Base Color"].default_value = lin
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0 if tex else metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = tuple(srgb_to_linear(c) for c in emit[:3]) + (1.0,)
        bsdf.inputs["Emission Strength"].default_value = emit[3]
    if tex:
        nt = mat.node_tree
        img = nt.nodes.new("ShaderNodeTexImage")
        img.image = bpy.data.images.load(tex_path(tex, "BC"), check_existing=True)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        nt.links.new(img.outputs["Color"], mix.inputs[6])
        mix.inputs[7].default_value = lin
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return mat


def prop_tile(mat: str) -> tuple[float, float]:
    tex = FLAT[mat][0]
    return tile(tex) if tex else (1.0, 1.0)


# ---------------------------------------------------------------- props
def prop_conduit() -> MeshBuilder:
    """2.8 m run hung under the ceiling: insulated water pipe, two conduits, cable bundle."""
    mb = MeshBuilder()
    x0, x1 = -1.4, 1.4
    mb.cylinder((x0, 0.0, -0.13), (x1, 0.0, -0.13), 0.055, "MAT_Int_Pipe_Blue", 10)
    for y, z in ((0.13, -0.08), (0.18, -0.08)):
        mb.cylinder((x0, y, z), (x1, y, z), 0.022, "MAT_Int_Conduit", 8)
    for i, (y, z) in enumerate(((-0.11, -0.05), (-0.125, -0.065), (-0.10, -0.07), (-0.135, -0.045))):
        mb.cylinder((x0, y, z), (x1, y, z), 0.008 + 0.002 * (i % 2), "MAT_Int_Cable", 5)
    for x in (-0.7, 0.7):  # hanger straps + rod
        mb.box(x - 0.015, x + 0.015, -0.07, 0.07, -0.19, -0.185, "MAT_Int_Conduit")
        mb.cylinder((x, 0.0, 0.0), (x, 0.0, -0.19), 0.006, "MAT_Int_Conduit", 6)
        mb.box(x - 0.01, x + 0.01, -0.07, -0.066, -0.19, -0.06, "MAT_Int_Conduit")
        mb.box(x - 0.01, x + 0.01, 0.066, 0.07, -0.19, -0.06, "MAT_Int_Conduit")
    return mb


def prop_riser() -> MeshBuilder:
    """Vertical pipes along a wall for one floor height."""
    mb = MeshBuilder()
    mb.cylinder((0.0, -0.09, 0.0), (0.0, -0.09, H), 0.05, "MAT_Int_Pipe_Blue", 10)
    mb.cylinder((0.14, -0.04, 0.0), (0.14, -0.04, H), 0.02, "MAT_Int_Conduit", 8)
    for z in (0.6, 2.2):
        mb.box(-0.07, 0.07, -0.15, 0.0, z, z + 0.03, "MAT_Int_Conduit", ("+y",))
    return mb


def prop_light() -> MeshBuilder:
    """Surface-mounted twin fluorescent fitting (1.25 m)."""
    mb = MeshBuilder()
    mb.box(-0.625, 0.625, -0.08, 0.08, -0.06, 0.0, "MAT_Int_Light_Housing", ("+z",))
    for y in (-0.035, 0.035):
        mb.cylinder((-0.59, y, -0.075), (0.59, y, -0.075), 0.013, "MAT_Int_Light_Tube", 8)
    for x in (-0.6, 0.6):
        mb.box(x - 0.015, x + 0.015, -0.06, 0.06, -0.095, -0.06, "MAT_Int_Light_Housing")
    return mb


def prop_meter_box() -> MeshBuilder:
    """Wall-mounted electric meter box with a reading window and a conduit going up."""
    mb = MeshBuilder()
    w, d, h, z0 = 0.36, 0.14, 0.48, 1.5
    mb.box(-w / 2, w / 2, -d, 0.0, z0, z0 + h, "MAT_Int_Metal_Painted", ("+y",))
    mb.box(-0.10, 0.10, -d - 0.005, -d, z0 + 0.28, z0 + 0.40, "MAT_Int_Glass_Dirty", ("+y",))
    mb.cylinder((0.0, -0.07, z0 + h), (0.0, -0.07, z0 + h + 0.7), 0.016, "MAT_Int_Conduit", 8)
    return mb


def prop_extinguisher() -> MeshBuilder:
    mb = MeshBuilder()
    mb.cylinder((0, 0, 0.0), (0, 0, 0.03), 0.08, "MAT_Int_Cable", 12, (True, False))
    mb.cylinder((0, 0, 0.03), (0, 0, 0.47), 0.075, "MAT_Int_Paint_Red", 12)
    mb.cylinder((0, 0, 0.47), (0, 0, 0.52), 0.045, "MAT_Int_Paint_Red", 12, (False, True))
    mb.box(-0.02, 0.02, -0.02, 0.02, 0.52, 0.58, "MAT_Int_Conduit")
    mb.box(-0.09, 0.03, -0.012, 0.012, 0.575, 0.59, "MAT_Int_Conduit")
    mb.cylinder((0.035, -0.07, 0.10), (0.035, -0.07, 0.54), 0.008, "MAT_Int_Cable", 5)
    return mb


def prop_handrail() -> MeshBuilder:
    """Landing / stair-well guard rail, 2.8 m: dark top rail, steel balusters."""
    mb = MeshBuilder()
    x0, x1 = -1.4, 1.4
    mb.box(x0, x1, -0.03, 0.03, 0.88, 0.92, "MAT_Int_Rail_Dark")
    mb.box(x0, x1, -0.012, 0.012, 0.08, 0.10, "MAT_Int_Rail_Dark")
    n = int((x1 - x0) / 0.12)
    for i in range(n + 1):
        x = x0 + 0.06 + i * ((x1 - x0 - 0.12) / n)
        mb.box(x - 0.008, x + 0.008, -0.008, 0.008, 0.10, 0.88, "MAT_Int_Rail_Dark", ("-z", "+z"))
    for x in (x0 + 0.02, x1 - 0.02):
        mb.box(x - 0.02, x + 0.02, -0.02, 0.02, 0.0, 0.88, "MAT_Int_Rail_Dark", ("+z",))
    return mb


def prop_window_grille() -> MeshBuilder:
    """Security bars over a window opening: 1.4 m wide, sill to head (1.5 m)."""
    mb = MeshBuilder()
    w, z0, z1 = 0.7, 0.0, 1.5
    m = "MAT_Int_Metal_Painted"
    mb.box(-w, w, -0.05, -0.03, z0, z0 + 0.03, m)
    mb.box(-w, w, -0.05, -0.03, z1 - 0.03, z1, m)
    mb.box(-w, -w + 0.03, -0.05, -0.03, z0, z1, m)
    mb.box(w - 0.03, w, -0.05, -0.03, z0, z1, m)
    for z in (0.5, 1.0):
        mb.box(-w, w, -0.055, -0.035, z, z + 0.02, m)
    for i in range(1, 11):
        x = -w + i * (2 * w / 11)
        mb.box(x - 0.007, x + 0.007, -0.047, -0.033, z0 + 0.03, z1 - 0.03, m, ("-z", "+z"))
    return mb



# ---------------------------------------------------------------- props: bare shell services
def _rods(mb: MeshBuilder, xs, z_end: float) -> None:
    for x in xs:
        mb.cylinder((x, 0.0, 0.0), (x, 0.0, z_end), 0.005, "MAT_Int_Galvanized", 6)


def prop_cable_tray() -> MeshBuilder:
    """2.8 m ladder cable tray (0.3 m) hung on threaded rods with a green cable bundle."""
    mb = MeshBuilder()
    x0, x1, w, zb = -1.4, 1.4, 0.15, -0.40
    m = "MAT_Int_Galvanized"
    for y in (-w, w):
        mb.box(x0, x1, y - 0.004, y + 0.004, zb, zb + 0.08, m, ("-x", "+x"))
    n = 9
    for i in range(n):
        x = x0 + 0.15 + i * (x1 - x0 - 0.3) / (n - 1)
        mb.box(x - 0.015, x + 0.015, -w, w, zb, zb + 0.01, m, ("-y", "+y"))
    for i, (y, r) in enumerate(((-0.07, 0.016), (-0.03, 0.014), (0.01, 0.016), (0.05, 0.013), (-0.05, 0.012))):
        z = zb + 0.01 + r + (0.02 if i == 4 else 0.0)
        mb.cylinder((x0, y, z), (x1, y, z), r, "MAT_Int_Cable_Green" if i % 2 == 0 else "MAT_Int_Cable", 6)
    for x in (-1.0, 1.0):
        mb.box(x - 0.02, x + 0.02, -w - 0.03, w + 0.03, zb - 0.02, zb, m)
        for y in (-w - 0.015, w + 0.015):
            mb.cylinder((x, y, 0.0), (x, y, zb - 0.02), 0.005, m, 6)
    return mb


def prop_sprinkler() -> MeshBuilder:
    """2.8 m red sprinkler branch with two pendent heads and rod hangers."""
    mb = MeshBuilder()
    z = -0.25
    mb.cylinder((-1.4, 0.0, z), (1.4, 0.0, z), 0.032, "MAT_Int_Pipe_Red", 10)
    for x in (-0.7, 0.7):
        mb.cylinder((x, 0.0, z - 0.03), (x, 0.0, z - 0.12), 0.014, "MAT_Int_Pipe_Red", 8)
        mb.cylinder((x, 0.0, z - 0.12), (x, 0.0, z - 0.15), 0.01, "MAT_Int_Galvanized", 8)
        mb.cylinder((x, 0.0, z - 0.15), (x, 0.0, z - 0.156), 0.028, "MAT_Int_Galvanized", 10, (True, True))
    for x in (-1.1, 0.0, 1.1):
        mb.box(x - 0.012, x + 0.012, -0.04, 0.04, z - 0.04, z - 0.032, "MAT_Int_Galvanized")
        mb.cylinder((x, 0.0, 0.0), (x, 0.0, z + 0.032), 0.005, "MAT_Int_Galvanized", 6)
    return mb


def prop_duct() -> MeshBuilder:
    """2.8 m spiral round duct (D 0.36 m) with seam rings and strap hangers."""
    mb = MeshBuilder()
    zc, r = -0.33, 0.18
    m = "MAT_Int_Galvanized"
    mb.cylinder((-1.4, 0.0, zc), (1.4, 0.0, zc), r, m, 14)
    for x in (-1.4, 0.0, 1.4):
        x0, x1 = max(x - 0.02, -1.4), min(x + 0.02, 1.4)
        mb.cylinder((x0, 0.0, zc), (x1, 0.0, zc), r + 0.006, m, 14)
    for x in (-0.8, 0.8):
        mb.box(x - 0.015, x + 0.015, -r - 0.01, r + 0.01, zc - r - 0.012, zc - r - 0.006, m)
        for y in (-r - 0.01, r + 0.01):
            mb.box(x - 0.015, x + 0.015, y - 0.002, y + 0.002, zc - r - 0.012, zc, m)
            mb.cylinder((x, y, 0.0), (x, y, zc), 0.005, m, 6)
    return mb


def prop_stud_track() -> MeshBuilder:
    """Leftover metal stud (C-channel 75 mm) from a stripped partition, floor to ceiling.
    Wall-mounted: back at local y = 0, opening away from the wall."""
    mb = MeshBuilder()
    m = "MAT_Int_Galvanized"
    hh = itex.CEILING_HEIGHT
    mb.box(-0.0375, 0.0375, -0.002, 0.0, 0.0, hh, m, ("+y",))
    for x in (-0.0375, 0.0355):
        mb.box(x, x + 0.002, -0.04, -0.002, 0.0, hh, m)
    return mb


def prop_outlet_box() -> MeshBuilder:
    """Wall outlet back box with the cover gone and two cut wire stubs."""
    mb = MeshBuilder()
    z0 = 0.3
    mb.box(-0.035, 0.035, -0.012, 0.0, z0, z0 + 0.11, "MAT_Int_Outlet", ("+y",))
    mb.box(-0.025, 0.025, -0.0125, -0.012, z0 + 0.02, z0 + 0.09, "MAT_Int_Cable", ("+y",))
    for x, ln in ((-0.012, 0.07), (0.012, 0.05)):
        mb.cylinder((x, -0.016, z0 + 0.02), (x, -0.016, z0 + 0.02 - ln), 0.003,
                    "MAT_Int_Cable_Green" if x < 0 else "MAT_Int_Cable", 5)
    return mb


PROPS = {
    "SM_Int_Conduit_2p8m": prop_conduit,
    "SM_Int_PipeRiser": prop_riser,
    "SM_Int_Light_Fluorescent": prop_light,
    "SM_Int_MeterBox": prop_meter_box,
    "SM_Int_FireExtinguisher": prop_extinguisher,
    "SM_Int_Handrail_2p8m": prop_handrail,
    "SM_Int_WindowGrille_1p4m": prop_window_grille,
    "SM_Int_CableTray_2p8m": prop_cable_tray,
    "SM_Int_Sprinkler_2p8m": prop_sprinkler,
    "SM_Int_Duct_2p8m": prop_duct,
    "SM_Int_StudTrack": prop_stud_track,
    "SM_Int_OutletBox": prop_outlet_box,
}


PREVIEW_COLS = 6  # preview shelf layout only


def build_props() -> dict[str, bpy.types.Object]:
    root = new_collection("COL_InteriorKit", bpy.context.scene.collection)
    col = new_collection("COL_Kit_Props", root)
    for name in FLAT:
        build_blender_material(name)
    objs = {}
    for i, (name, fn) in enumerate(PROPS.items()):
        obj = meshkit.make_object(name, fn(), col, prop_tile)
        hung = any(k in name for k in ("Conduit", "Light", "CableTray", "Sprinkler", "Duct"))
        col_i, row = i % PREVIEW_COLS, i // PREVIEW_COLS
        obj.location = (col_i * 3.2, 0.0, (2.0 if hung else 0.0) - row * 3.2)
        objs[name] = obj
    return objs


def report(objs) -> None:
    total = 0
    for name, o in objs.items():
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += tris
        print("[int] %-30s tris=%5d mats=%s" % (name, tris, [m.name for m in o.data.materials]))
    print("[int] props=%d total_tris=%d" % (len(objs), total))


def export_glb(objs) -> None:
    os.makedirs(DIR_MODEL, exist_ok=True)
    path = os.path.join(DIR_MODEL, "interior_props.glb")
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
    print("[int] glb ->", path)


def setup_preview(objs) -> None:
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("CAM_Preview_Props")
    cam_data.lens = 18
    cam = bpy.data.objects.new("CAM_Preview_Props", cam_data)
    scene.collection.objects.link(cam)
    span = 3.2 * (min(len(objs), PREVIEW_COLS) - 1)
    rows = (len(objs) + PREVIEW_COLS - 1) // PREVIEW_COLS
    cam.location = (span / 2, -11.5, 1.2 - (rows - 1) * 1.6)
    cam.rotation_euler = (math.radians(86), 0, 0)
    scene.camera = cam
    sun = bpy.data.objects.new("LGT_Sun", bpy.data.lights.new("LGT_Sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(-25))
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("WLD_Preview")
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.3, 0.32, 0.35, 1)
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    scene.view_settings.view_transform = "AgX"


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    scale = float(argv[argv.index("--scale") + 1]) if "--scale" in argv else 1.0
    preview = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--skip-textures" not in argv or not os.path.exists(tex_path("SteelPaint", "BC")):
        write_textures(scale)
    write_godot_materials()
    objs = build_props()
    report(objs)
    export_glb(objs)
    setup_preview(objs)
    os.makedirs(DIR_SOURCE, exist_ok=True)
    gdignore = os.path.join(DIR_SOURCE, ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "w").close()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DIR_SOURCE, "interior_props.blend"),
                                relative_remap=True, compress=True)
    if preview:
        bpy.context.scene.render.filepath = preview
        bpy.ops.render.render(write_still=True)
        print("[int] preview ->", preview)


if __name__ == "__main__":
    main()
