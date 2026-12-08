"""bpy helpers to write numpy texture maps as PNG (Blender's bundled Python)."""

from __future__ import annotations

import os

import bpy
import numpy as np

# map key -> (file suffix, Blender colorspace)
MAP_KINDS = {"bc": ("BC", "sRGB"), "n": ("N", "Non-Color"), "orm": ("ORM", "Non-Color"),
             "mask": ("Mask", "Non-Color")}


def save_png(arr: np.ndarray, path: str, colorspace: str) -> None:
    """arr: (H, W, 1|3|4) float in [0, 1], row 0 = top. Alpha is kept when present."""
    h, w = arr.shape[:2]
    c = arr.shape[2] if arr.ndim == 3 else 1
    a = arr.reshape(h, w, c)[::-1]
    if c == 1:
        a = np.repeat(a, 3, axis=-1)
    alpha = c == 4
    if not alpha:
        a = np.concatenate([a[..., :3], np.ones((h, w, 1), np.float32)], axis=-1)
    img = bpy.data.images.new("tmp_" + os.path.basename(path), w, h, alpha=alpha)
    img.colorspace_settings.name = colorspace
    img.alpha_mode = "STRAIGHT"
    img.pixels.foreach_set(np.ascontiguousarray(a, np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def write_maps(maps: dict, out_dir: str, name: str) -> list[str]:
    """Write every map of a texture set as T_<name>_<KIND>.png. Returns the paths."""
    os.makedirs(out_dir, exist_ok=True)
    paths = []
    for key, arr in maps.items():
        suffix, colorspace = MAP_KINDS[key]
        path = os.path.join(out_dir, "T_%s_%s.png" % (name, suffix))
        save_png(arr, path, colorspace)
        paths.append(path)
    return paths
