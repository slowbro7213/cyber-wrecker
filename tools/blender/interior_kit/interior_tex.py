"""Seamless tiling textures for the apartment interior (worn public corridors / old units).

Pure numpy (no bpy). Map conventions and helpers: ../common/texlib.py.

Surface sets return {"bc", "n", "orm"}; mask sets return {"mask"}.
Where "bc" has 4 channels, alpha is the *paint mask* (1 = painted surface the shader may
tint, 0 = bare material showing through: peeled plaster, rust, torn paper).

Tile sizes are in meters (u, v). Wall tiles are one floor tall so the shader can line them
up with floor levels (Balance.FLOOR_HEIGHT); keep FLOOR_HEIGHT / CEILING_HEIGHT in sync.
"""

from __future__ import annotations

import os
import sys

import numpy as np

_COMMON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "common")
if _COMMON not in sys.path:
    sys.path.insert(0, _COMMON)
from texlib import (anisotropic_noise, height_to_normal, joint_profile,  # noqa: E402
                    pack_maps, periodic_noise, rng, uv_grid)

FLOOR_HEIGHT = 3.075
CEILING_HEIGHT = 2.875
MODULE_WIDTH = 2.8


# ---------------------------------------------------------------- shared patterns
def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blur(img: np.ndarray, radius: int) -> np.ndarray:
    """Periodic box blur (separable, via cumulative sums on a wrapped image)."""
    out = img
    for axis in (0, 1):
        pad = np.concatenate([np.take(out, range(-radius, 0), axis=axis), out,
                              np.take(out, range(0, radius + 1), axis=axis)], axis=axis)
        c = np.cumsum(pad, axis=axis, dtype=np.float64)
        n = out.shape[axis]
        hi = np.take(c, range(2 * radius + 1, 2 * radius + 1 + n), axis=axis)
        lo = np.take(c, range(0, n), axis=axis)
        out = ((hi - lo) / (2 * radius + 1)).astype(np.float32)
    return out


def voronoi_edges(size: int, seed: int, count: int, aspect: float = 1.0) -> tuple[np.ndarray, np.ndarray]:
    """Periodic Voronoi: returns (F2 - F1 distance in tile units, nearest cell id)."""
    pts = rng(seed).random((count, 2))
    u, v = uv_grid(size)
    f1 = np.full((size, size), 9.0, np.float32)
    f2 = np.full((size, size), 9.0, np.float32)
    cell = np.zeros((size, size), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(u - px)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(v - py)
        dy = np.minimum(dy, 1.0 - dy) * aspect
        d = np.sqrt(dx * dx + dy * dy).astype(np.float32)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        cell = np.where(closer, i, cell)
        f1 = np.where(closer, d, f1)
    return f2 - f1, cell


def crack_lines(size: int, seed: int, count: int, width_px: float, keep: float) -> np.ndarray:
    """Branching hairline cracks: Voronoi edges broken up by noise. keep = fraction kept."""
    edge, _ = voronoi_edges(size, seed, count)
    wobble = periodic_noise(size, seed + 1, 20, 120, 0.7) * 0.004
    line = 1.0 - smoothstep(0.0, width_px / size, np.abs(edge + wobble))
    gate = periodic_noise(size, seed + 2, 2, 10, 1.0)
    thr = np.quantile(gate, 1.0 - keep)
    return (line * smoothstep(thr, thr + 0.4, gate)).astype(np.float32)


def blobs(size: int, seed: int, lo: float, hi: float, thr: float) -> np.ndarray:
    """Irregular spots (0/1-ish) from thresholded band-limited noise."""
    n = periodic_noise(size, seed, lo, hi, 0.3)
    return smoothstep(thr, thr + 0.25, n)


# ---------------------------------------------------------------- walls
def plaster_paint(size: int = 2048, seed: int = 101) -> dict:
    """Painted plaster over concrete. Tile = 2.8 m x one floor (v = 0 at the floor).

    Peeling (more near the floor and below the ceiling), water streaks from the ceiling,
    grime along the floor and a dirty hand height band. Alpha = paint mask; the shader
    applies the dado / upper colours there.
    """
    u, v = uv_grid(size)
    z = v * FLOOR_HEIGHT                              # meters above floor
    ceil_v = CEILING_HEIGHT / FLOOR_HEIGHT

    patches = periodic_noise(size, seed, 3, 24, 1.0)
    fine = periodic_noise(size, seed + 1, 40, 200, 0.6)
    damp_low = np.exp(-z / 0.35)                      # rising damp at the floor
    damp_top = np.exp(-np.clip(ceil_v - v, 0, None) * FLOOR_HEIGHT / 0.25)
    peel_field = patches + fine * 0.25 + damp_low * 1.6 + damp_top * 1.3
    peel = smoothstep(2.05, 2.15, peel_field)         # 1 = paint gone
    paint = 1.0 - peel
    rim = np.clip(blur(peel, 3) - peel, 0, 1) * 4.0   # lifted paint edge just outside

    roller = anisotropic_noise(size, seed + 2, 400, 30)
    paint_lum = 0.88 + patches * 0.008 + roller * 0.006
    under = 0.62 + periodic_noise(size, seed + 3, 8, 80, 0.8) * 0.05
    skim = smoothstep(0.3, 0.8, periodic_noise(size, seed + 4, 4, 30, 1.0))
    bare = np.stack([under + skim * 0.12, under + skim * 0.11, under + skim * 0.08], -1)

    streak = anisotropic_noise(size, seed + 5, 60, 2.5)
    stain = np.clip(streak * 0.5 + 0.15, 0, 1) * smoothstep(0.35, 0.0, ceil_v - v) * 0.6
    grime = np.exp(-z / 0.12) * 0.35 + smoothstep(0.9, 1.6, z) * smoothstep(1.7, 1.2, z) * \
        np.clip(periodic_noise(size, seed + 6, 6, 40, 0.8) * 0.5 + 0.4, 0, 1) * 0.12
    cracks = crack_lines(size, seed + 7, 14, 1.4, 0.35)

    stain_tint = np.array([0.93, 0.90, 0.84])
    painted = paint_lum[..., None] * (1.0 - stain[..., None] * (1.0 - stain_tint) * 1.4)
    rgb = painted * paint[..., None] + bare * peel[..., None]
    rgb *= (1.0 - grime[..., None]) * (1.0 - cracks[..., None] * 0.45)
    rgb *= (1.0 + rim[..., None] * 0.06)
    bc = np.concatenate([rgb, paint[..., None]], -1)

    h = paint * 0.6 + rim * 0.15 + fine * 0.01 + roller * 0.004 - cracks * 0.8
    rough = 0.72 + peel * 0.2 + stain * 0.08
    ao = 1.0 - cracks * 0.5 - peel * 0.1
    return pack_maps(bc, h, 3.0, rough, ao)


def wallpaper(size: int = 2048, seed: int = 131) -> dict:
    """Old vinyl wallpaper inside the units: 3 rolls per 2.8 m (seams lift), a small
    printed lattice motif, yellowing and water rings. Alpha = paper (0 = torn)."""
    u, v = uv_grid(size)
    z = v * FLOOR_HEIGHT
    rolls = 3
    seam = joint_profile(u, rolls, 0.0008, 0.0015)
    seam_lift = joint_profile(u, rolls, 0.004, 0.006) * (1.0 - seam)

    # Motif: 6 per roll horizontally, 22 per floor vertically; diamond lattice + dots.
    mu = (u * rolls * 6) % 1.0
    mv = (v * 22 + 0.5 * (np.floor(u * rolls * 6) % 2)) % 1.0
    diamond = np.abs(mu - 0.5) + np.abs(mv - 0.5)
    lattice = 1.0 - smoothstep(0.02, 0.05, np.abs(diamond - 0.42))
    dots = 1.0 - smoothstep(0.05, 0.09, np.sqrt((mu - 0.5) ** 2 + (mv - 0.5) ** 2))
    emboss = periodic_noise(size, seed, 120, 500, 0.2)

    low = periodic_noise(size, seed + 1, 2, 12, 1.2)
    yellow = np.clip(0.4 + low * 0.25 + smoothstep(0.5, 1.0, v) * 0.2, 0, 1)
    base = np.array([0.90, 0.86, 0.76])
    ink = np.array([0.80, 0.74, 0.62])
    rgb = base * (1.0 - lattice[..., None] * 0.5 - dots[..., None] * 0.6) + \
        ink * (lattice[..., None] * 0.5 + dots[..., None] * 0.6)
    rgb = rgb * (1.0 - yellow[..., None] * np.array([0.02, 0.06, 0.16]))

    # Water rings: blotches with darker rims
    ring_field = periodic_noise(size, seed + 2, 3, 14, 1.0)
    ring_core = smoothstep(2.0, 2.3, ring_field)
    ring_rim = np.clip(smoothstep(1.9, 2.05, ring_field) - ring_core, 0, 1)
    rgb *= (1.0 - ring_core[..., None] * np.array([0.03, 0.08, 0.18]))
    rgb *= (1.0 - ring_rim[..., None] * 0.18)

    # Tears start at seams and near the floor
    tear_field = periodic_noise(size, seed + 3, 4, 30, 1.0) * 0.8 + seam_lift * 2.0 + np.exp(-z / 0.25) * 2.0
    tear = smoothstep(2.75, 2.85, tear_field)
    paper = 1.0 - tear
    bare = np.stack([np.full_like(u, 0.58), np.full_like(u, 0.57), np.full_like(u, 0.54)], -1)
    grime = np.exp(-z / 0.1) * 0.3
    rgb = rgb * paper[..., None] + bare * tear[..., None]
    rgb *= (1.0 - grime[..., None]) * (1.0 - seam[..., None] * 0.25)
    bc = np.concatenate([rgb, paper[..., None]], -1)

    h = paper * 0.3 + emboss * 0.02 + lattice * 0.03 + seam_lift * 0.12 - seam * 0.2
    rough = 0.62 + ring_core * 0.08 + tear * 0.25
    ao = 1.0 - seam * 0.3 - tear * 0.1
    return pack_maps(bc, h, 2.5, rough, ao)


# ---------------------------------------------------------------- ceilings / floors
def ceiling_tile(size: int = 2048, seed: int = 151) -> dict:
    """Mineral-fibre acoustic tiles, 600 mm grid (4 x 4 per 2.4 m tile) with exposed T-bar,
    fissured surface, per-tile tone and water-stained tiles."""
    u, v = uv_grid(size)
    tiles = 4
    tbar = np.maximum(joint_profile(u, tiles, 0.010, 0.002), joint_profile(v, tiles, 0.010, 0.002))
    tid = (np.floor(u * tiles) + np.floor(v * tiles) * tiles).astype(int)
    tone = rng(seed).normal(0, 0.025, tiles * tiles)[tid]
    stained = rng(seed + 1).random(tiles * tiles) < 0.22
    # Local tile coords for the stain rings
    lu, lv = (u * tiles) % 1.0 - 0.5, (v * tiles) % 1.0 - 0.5
    cx = rng(seed + 2).uniform(-0.2, 0.2, (tiles * tiles, 2))
    r = np.sqrt((lu - cx[tid, 0]) ** 2 + (lv - cx[tid, 1]) ** 2)
    warp = periodic_noise(size, seed + 3, 4, 16, 1.0) * 0.04
    stain_core = (1.0 - smoothstep(0.18, 0.32, r + warp)) * stained[tid]
    stain_rim = np.clip(smoothstep(0.24, 0.31, r + warp) - smoothstep(0.31, 0.35, r + warp), 0, 1) \
        * stained[tid]

    fissure = periodic_noise(size, seed + 4, 150, 450, 0.3)
    fissure = smoothstep(1.6, 2.4, fissure)
    pin = smoothstep(2.4, 2.9, periodic_noise(size, seed + 5, 300, 800, 0.0))
    lum = (0.86 + tone) * (1.0 - fissure * 0.25 - pin * 0.3)
    rgb = lum[..., None] * np.ones(3)
    rgb *= 1.0 - stain_core[..., None] * np.array([0.04, 0.10, 0.22])
    rgb *= 1.0 - stain_rim[..., None] * np.array([0.15, 0.22, 0.32])
    bar = np.array([0.70, 0.70, 0.69])
    rgb = rgb * (1.0 - tbar[..., None]) + bar * tbar[..., None]

    h = tbar * 0.6 - fissure * 0.3 - pin * 0.4 + tone * 0.5
    rough = 0.92 - tbar * 0.35
    ao = 1.0 - fissure * 0.2 - pin * 0.3 - joint_profile(u, tiles, 0.022, 0.01) * 0.25 \
        - joint_profile(v, tiles, 0.022, 0.01) * 0.25
    return pack_maps(rgb, h, 2.0, rough, np.clip(ao, 0.4, 1))


def terrazzo(size: int = 2048, seed: int = 171) -> dict:
    """Polished terrazzo (core halls / stairs) with divider strips every 1.2 m."""
    u, v = uv_grid(size)
    strip = np.maximum(joint_profile(u, 2, 0.0025, 0.001), joint_profile(v, 2, 0.0025, 0.001))
    matrix = 0.70 + periodic_noise(size, seed, 4, 40, 1.0) * 0.02
    rgb = matrix[..., None] * np.array([1.0, 0.99, 0.95])
    chips = [  # (colour, noise band lo, hi, threshold)
        (np.array([0.93, 0.92, 0.88]), 90, 260, 2.0),
        (np.array([0.20, 0.20, 0.21]), 110, 300, 2.25),
        (np.array([0.48, 0.47, 0.45]), 70, 220, 2.1),
        (np.array([0.36, 0.42, 0.34]), 110, 300, 2.5),
        (np.array([0.62, 0.45, 0.36]), 110, 300, 2.6),
    ]
    chip_any = np.zeros_like(u)
    for i, (col, lo, hi, thr) in enumerate(chips):
        m = blobs(size, seed + 10 + i, lo, hi, thr)
        rgb = rgb * (1.0 - m[..., None]) + col * m[..., None]
        chip_any = np.maximum(chip_any, m)
    brass = np.array([0.55, 0.47, 0.30])
    rgb = rgb * (1.0 - strip[..., None]) + brass * strip[..., None]

    wear = smoothstep(-0.2, 1.4, periodic_noise(size, seed + 20, 1, 5, 1.3))
    scuff = anisotropic_noise(size, seed + 21, 200, 15)
    dirt = smoothstep(0.8, 2.2, periodic_noise(size, seed + 22, 6, 50, 0.8))
    rgb *= (1.0 - dirt[..., None] * 0.18) * (1.0 - wear[..., None] * 0.05)
    cracks = crack_lines(size, seed + 23, 10, 1.2, 0.25)
    rgb *= 1.0 - cracks[..., None] * 0.5

    h = chip_any * 0.05 - strip * 0.1 - cracks * 0.6 + scuff * 0.01
    rough = 0.22 + wear * 0.28 + dirt * 0.2 + np.abs(scuff) * 0.04 + cracks * 0.3
    ao = 1.0 - cracks * 0.4 - dirt * 0.1
    return pack_maps(rgb, h, 1.5, rough, ao, 0.0)


def vinyl_jangpan(size: int = 2048, seed: int = 191) -> dict:
    """Glossy yellow vinyl floor sheet of old Korean flats. Tile 3.6 m, 1.8 m rolls (2 seams),
    faint printed fibre pattern, furniture marks, cigarette burns and scuffs."""
    u, v = uv_grid(size)
    seam = joint_profile(u, 2, 0.0008, 0.0012)
    fibre = anisotropic_noise(size, seed, 30, 220) * 0.5 + anisotropic_noise(size, seed + 1, 220, 30) * 0.5
    blot = periodic_noise(size, seed + 2, 6, 40, 0.9)
    base = np.array([0.78, 0.63, 0.40])
    rgb = base * (1.0 + fibre[..., None] * 0.025 + blot[..., None] * 0.03)
    burns = blobs(size, seed + 3, 200, 500, 2.9)
    scuff = smoothstep(0.5, 2.0, anisotropic_noise(size, seed + 4, 90, 8))
    wear = smoothstep(0.2, 1.6, periodic_noise(size, seed + 5, 1, 6, 1.3))
    rgb *= (1.0 - burns[..., None] * 0.7) * (1.0 - scuff[..., None] * 0.08) * (1.0 - seam[..., None] * 0.4)
    rgb = rgb * (1.0 - wear[..., None] * 0.15) + np.array([0.5, 0.42, 0.3]) * wear[..., None] * 0.1

    h = -seam * 0.5 - burns * 0.3 + fibre * 0.01 - scuff * 0.02
    rough = 0.30 + wear * 0.25 + scuff * 0.15 + burns * 0.4
    ao = 1.0 - seam * 0.3
    return pack_maps(rgb, h, 1.5, rough, ao)


def concrete_floor(size: int = 2048, seed: int = 211) -> dict:
    """Worn troweled concrete (corridors / bare unit floors): trowel swirls, stains,
    oil and water marks, hairline cracks."""
    u, v = uv_grid(size)
    low = periodic_noise(size, seed, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 1, 10, 80, 0.8)
    swirl = anisotropic_noise(size, seed + 2, 25, 140) * 0.5 + anisotropic_noise(size, seed + 3, 140, 25) * 0.5
    pores = smoothstep(2.2, 2.6, periodic_noise(size, seed + 4, 300, 900, 0.0))
    stains = smoothstep(0.6, 1.8, periodic_noise(size, seed + 5, 3, 20, 1.0))
    oil = smoothstep(1.6, 2.8, periodic_noise(size, seed + 6, 3, 18, 1.0))
    cracks = crack_lines(size, seed + 7, 8, 1.6, 0.4)
    lum = 0.50 + low * 0.03 + mid * 0.02 + swirl * 0.012 - pores * 0.1
    rgb = lum[..., None] * np.array([1.0, 0.99, 0.97])
    rgb *= 1.0 - stains[..., None] * np.array([0.10, 0.11, 0.12])
    rgb *= 1.0 - oil[..., None] * 0.15
    rgb *= 1.0 - cracks[..., None] * 0.55
    h = low * 0.04 + swirl * 0.02 - pores * 0.3 - cracks * 0.8
    rough = 0.80 - oil * 0.25 - stains * 0.05 + pores * 0.1
    ao = 1.0 - cracks * 0.5 - pores * 0.3
    return pack_maps(rgb, h, 2.0, rough, ao)


# ---------------------------------------------------------------- metal
def steel_paint(size: int = 2048, seed: int = 231) -> dict:
    """Painted steel (unit doors, meter boxes, rails): chipped paint with rust,
    scratches and hand grime. Tile 1.2 m. Alpha = paint (0 = rust / bare steel)."""
    u, v = uv_grid(size)
    chips = periodic_noise(size, seed, 8, 60, 0.9) + periodic_noise(size, seed + 1, 60, 220, 0.5) * 0.4
    chip = smoothstep(2.4, 2.55, chips)
    rust_spread = np.clip(blur(chip, 6) * 1.6, 0, 1)
    scratch = smoothstep(0.85, 1.0, np.abs(anisotropic_noise(size, seed + 2, 600, 4)) / 3.0)
    scratch *= smoothstep(0.3, 1.2, periodic_noise(size, seed + 3, 2, 10, 1.0))
    paint = np.clip(1.0 - chip - scratch * 0.8, 0, 1)
    orange = np.array([0.42, 0.22, 0.10])
    steel = np.array([0.45, 0.45, 0.46])
    rustmix = smoothstep(0.2, 0.9, periodic_noise(size, seed + 4, 30, 200, 0.6) * 0.5 + 0.5)
    bare = steel * (1.0 - rustmix[..., None]) + orange * rustmix[..., None]
    paint_lum = 0.86 + periodic_noise(size, seed + 5, 3, 30, 1.0) * 0.015
    grime = smoothstep(0.6, 2.2, periodic_noise(size, seed + 6, 2, 12, 1.0)) * 0.06
    stain = rust_spread * (1.0 - chip) * 0.25
    painted = paint_lum[..., None] * (1.0 - stain[..., None] * np.array([0.25, 0.45, 0.6]))
    rgb = painted * paint[..., None] + bare * (1.0 - paint[..., None])
    rgb *= 1.0 - grime[..., None]
    bc = np.concatenate([rgb, paint[..., None]], -1)

    h = paint * 0.4 - chip * 0.1 + rustmix * (1.0 - paint) * 0.15
    rough = 0.5 * paint + (0.85 * rustmix + 0.35 * (1.0 - rustmix)) * (1.0 - paint) + grime * 0.3
    metal = (1.0 - paint) * (1.0 - rustmix) * 0.9
    ao = 1.0 - chip * 0.2
    maps = pack_maps(bc, h, 3.0, rough, ao)
    maps["orm"][..., 2] = np.clip(metal, 0, 1)
    return maps


# ---------------------------------------------------------------- shader masks
def crack_mask(size: int = 2048, seed: int = 251) -> dict:
    """Damage overlay for the interior shader. Single channel: crack strength scaled by a
    per-cell reveal order, so the shader shows more cracks as `damage` rises
    (visible where mask > 1 - damage). Tile 2 m."""
    big_edge, cell = voronoi_edges(size, seed, 18)
    small = crack_lines(size, seed + 1, 60, 1.3, 0.6)
    wobble = periodic_noise(size, seed + 2, 20, 100, 0.7) * 0.004
    big = 1.0 - smoothstep(0.0, 2.6 / size, np.abs(big_edge + wobble))
    order = rng(seed + 3).random(18)[cell]                 # reveal priority per region
    strength = np.maximum(big, small * 0.8)
    mask = strength * (0.25 + 0.75 * (1.0 - order))
    return {"mask": mask[..., None].astype(np.float32)}


def grime_macro(size: int = 1024, seed: int = 271) -> dict:
    """Low-frequency grime / tone variation sampled at a large world scale (8 m tile) to
    break up visible repetition. Single channel, mean ~0.5."""
    n = periodic_noise(size, seed, 1, 10, 1.4)
    n2 = periodic_noise(size, seed + 1, 10, 40, 0.8)
    m = 0.5 + n * 0.16 + n2 * 0.05
    return {"mask": np.clip(m, 0, 1)[..., None].astype(np.float32)}


# name -> (generator, tile size (u, v) in meters, default size)
TEXTURE_SETS = {
    "PlasterPaint": (plaster_paint, (MODULE_WIDTH, FLOOR_HEIGHT), 2048),
    "Wallpaper": (wallpaper, (MODULE_WIDTH, FLOOR_HEIGHT), 2048),
    "CeilingTile": (ceiling_tile, (2.4, 2.4), 2048),
    "Terrazzo": (terrazzo, (2.4, 2.4), 2048),
    "VinylJangpan": (vinyl_jangpan, (3.6, 3.6), 2048),
    "ConcreteFloor": (concrete_floor, (3.0, 3.0), 2048),
    "SteelPaint": (steel_paint, (1.2, 1.2), 2048),
    "Cracks": (crack_mask, (2.0, 2.0), 2048),
    "GrimeMacro": (grime_macro, (8.0, 8.0), 1024),
}
