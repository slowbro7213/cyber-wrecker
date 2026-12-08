"""Patch Godot .import files for kit assets (plain Python, no Godot / bpy needed).

Run AFTER Godot has imported the files once (`Godot --headless --path . --import`), then
import again so the new settings take effect:

    python tools/blender/common/godot_import.py <set>        e.g. apartment, interior
    "C:/Program Files/Godot/Godot.exe" --headless --path . --import

What it does for assets/{models,textures,materials}/<set>/:
  * every *.glb.import: map each material named like a .tres in assets/materials/<set>/
    to that file (use_external), so GLBs carry no images and share textures.
  * every texture *.png.import: 3D settings (VRAM compressed + mipmaps); *_N.png also
    compress/normal_map=1. Headless imports do not detect 3D usage on their own.
"""

from __future__ import annotations

import glob
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))


def _res(path: str) -> str:
    return "res://" + os.path.relpath(path, ROOT).replace(os.sep, "/")


def patch_scene(import_file: str, mat_dir: str) -> int:
    mats = sorted(os.path.splitext(f)[0] for f in os.listdir(mat_dir) if f.endswith(".tres"))
    entries = []
    for m in mats:
        path = _res(os.path.join(mat_dir, m + ".tres"))
        entries.append('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n'
                       '"use_external/path": "%s"\n}' % (m, path, path))
    block = '_subresources={\n"materials": {\n' + ",\n".join(entries) + "\n}\n}"
    with open(import_file, encoding="utf-8") as f:
        text = f.read()
    # _subresources is the last multi-line value before gltf/* keys; replace up to them.
    text, n = re.subn(r"_subresources=\{.*?\n\}(?=\ngltf/|\n*$)", block, text, flags=re.S)
    if n == 0:
        text, n = re.subn(r"_subresources=\{\}", block, text)
    with open(import_file, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return len(mats) if n else 0


def patch_texture(import_file: str) -> None:
    with open(import_file, encoding="utf-8") as f:
        text = f.read()
    text = re.sub(r"compress/mode=\d", "compress/mode=2", text)
    text = text.replace("mipmaps/generate=false", "mipmaps/generate=true")
    normal = 1 if import_file.endswith("_N.png.import") else 0
    text = re.sub(r"compress/normal_map=\d", "compress/normal_map=%d" % normal, text)
    with open(import_file, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main(kit_set: str) -> None:
    mat_dir = os.path.join(ROOT, "assets", "materials", kit_set)
    for imp in glob.glob(os.path.join(ROOT, "assets", "models", kit_set, "*.glb.import")):
        print("scene   %s: %d materials" % (_res(imp), patch_scene(imp, mat_dir)))
    texs = glob.glob(os.path.join(ROOT, "assets", "textures", kit_set, "*.png.import"))
    for imp in texs:
        patch_texture(imp)
    print("texture %d files" % len(texs))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
