"""Seamless tiling PBR texture generator for the apartment facade kit.

Pure numpy (no bpy). Helpers and map conventions live in ../common/texlib.py.

Tile sizes (meters) are fixed by the kit grid and must match build_kit.TILE.
"""

from __future__ import annotations

import os
import sys

import numpy as np

_COMMON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "common")
if _COMMON not in sys.path:
    sys.path.insert(0, _COMMON)
from texlib import (anisotropic_noise, joint_profile, pack_maps,  # noqa: E402,F401
                    periodic_noise, rng, seam_error, uv_grid)

# Kit grid (keep in sync with scripts/core/balance.gd).
FLOOR_HEIGHT = 3.075
MODULE_WIDTH = 2.8


def panel_siding(size: int = 2048, seed: int = 11) -> dict:
    """Painted metal/ceramic facade panels. Neutral light base, tinted by material.

    Tile = 2.8 m x 3.075 m (one module x one floor): 5 horizontal joints, 1 vertical joint
    at the tile edge, so joints line up with floor lines and module edges.
    """
    u, v = uv_grid(size)
    joint_h = joint_profile(v, 5, 0.0035, 0.0025)
    joint_v = joint_profile(u, 1, 0.0030, 0.0020)
    joints = np.maximum(joint_h, joint_v)

    low = periodic_noise(size, seed, 1, 6, 1.2)
    grain = periodic_noise(size, seed + 1, 60, 400, 0.5)
    # Per-panel tone shift (5 strips per tile)
    strip = np.floor(v * 5).astype(int) % 5
    strip_tone = rng(seed + 2).normal(0, 0.012, 5)[strip]
    # Weathering: soft vertical streaks hanging under each horizontal joint
    streak = anisotropic_noise(size, seed + 3, 40, 3)
    below = ((v * 5) % 1.0)  # 0 at joint below, ~1 just under the joint above
    drip = np.clip(below - 0.55, 0, 1) / 0.45 * np.clip(streak * 0.5 + 0.3, 0, 1)

    lum = 0.86 + low * 0.018 + grain * 0.008 + strip_tone - drip * 0.02
    lum = lum * (1.0 - joints * 0.62)
    bc = np.stack([lum * 1.00, lum * 0.995, lum * 0.985], axis=-1)

    h = -joints * 1.0 + low * 0.02 + grain * 0.01
    rough = 0.52 + low * 0.03 + drip * 0.06 + joints * 0.25
    ao = 1.0 - joints * 0.55
    return pack_maps(bc, h, 2.2, rough, ao)


def limestone(size: int = 2048, seed: int = 23) -> dict:
    """Lobby limestone cladding. Tile = 2.8 m x 3.075 m: 6 courses (even, so the running
    bond wraps), 2 stones per course, alternate courses offset half a stone."""
    u, v = uv_grid(size)
    course = np.floor(v * 6).astype(int)
    u_off = (u + (course % 2) * 0.25) % 1.0
    joint_h = joint_profile(v, 6, 0.003, 0.002)
    joint_v = joint_profile(u_off, 2, 0.0028, 0.002)
    joints = np.maximum(joint_h, joint_v)

    stone_id = course * 2 + np.floor(u_off * 2).astype(int)
    tones = rng(seed).normal(0, 0.028, 12)
    tone = tones[stone_id % 12]

    low = periodic_noise(size, seed + 1, 2, 10, 1.0)
    speck = periodic_noise(size, seed + 2, 200, 700, 0.0)
    speck = np.where(speck > 2.1, -0.06, np.where(speck < -2.4, 0.03, 0.0))
    veins = anisotropic_noise(size, seed + 3, 25, 6)

    base = np.array([0.86, 0.81, 0.72])
    lum = 1.0 + tone + low * 0.02 + speck + veins * 0.012
    lum = lum * (1.0 - joints * 0.45)
    bc = base[None, None, :] * lum[..., None]

    h = -joints + low * 0.03 + speck * 0.3
    rough = 0.62 + low * 0.04 + joints * 0.2
    ao = 1.0 - joints * 0.5
    return pack_maps(bc, h, 2.0, rough, ao)


def concrete(size: int = 2048, seed: int = 37) -> dict:
    """Raw form-finished concrete. Tile = 3.0 m x 3.0 m with 2 x 4 formwork panels
    and tie holes at panel corners."""
    u, v = uv_grid(size)
    form = np.maximum(joint_profile(u, 2, 0.0015, 0.0015), joint_profile(v, 4, 0.0015, 0.0015))

    # Tie holes: small dark dots at (k/4 + 1/8) grid
    # Tie holes: small dark dots at the center of a 4 x 8 cell grid (2 per form panel
    # horizontally, 2 per panel vertically); radius in pixels.
    tu_px = ((u * 4) % 1.0 - 0.5) * size / 4
    tv_px = ((v * 8) % 1.0 - 0.5) * size / 8
    ties = np.clip(1.0 - np.sqrt(tu_px ** 2 + tv_px ** 2) / (size / 400), 0, 1)

    low = periodic_noise(size, seed, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 1, 10, 60, 0.8)
    pores = periodic_noise(size, seed + 2, 300, 900, 0.0)
    pores = np.where(pores > 2.3, 1.0, 0.0)

    lum = 0.56 + low * 0.03 + mid * 0.015 - pores * 0.12 - form * 0.06 - ties * 0.3
    bc = np.stack([lum, lum * 0.99, lum * 0.97], axis=-1)

    h = low * 0.05 + mid * 0.03 - pores * 0.4 - form * 0.3 - ties * 1.0
    rough = 0.86 + mid * 0.03 - form * 0.05
    ao = 1.0 - pores * 0.4 - ties * 0.6
    return pack_maps(bc, h, 2.5, rough, ao)


# name -> (generator, tile size in meters (u, v))
TEXTURE_SETS = {
    "PanelSiding": (panel_siding, (MODULE_WIDTH, FLOOR_HEIGHT)),
    "Limestone": (limestone, (MODULE_WIDTH, FLOOR_HEIGHT)),
    "Concrete": (concrete, (3.0, 3.0)),
}
