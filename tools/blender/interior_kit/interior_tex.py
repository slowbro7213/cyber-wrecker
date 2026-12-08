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
DOOR_HEIGHT = 2.625     # Balance.DOOR_HEIGHT (door / tall window head)
SILL_HEIGHT = 1.125     # Balance.SILL_HEIGHT (waist window sill)
WALL_THICKNESS = 0.2    # Balance.WALL_THICKNESS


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


def warp(img: np.ndarray, seed: int, amp_px: float) -> np.ndarray:
    """Periodic domain warp: sample img at pixel offsets from band-limited noise, so straight
    Voronoi edges become wandering cracks without breaking up."""
    n = img.shape[0]
    dy = np.round(periodic_noise(n, seed, 8, 60, 0.7) * amp_px).astype(int)
    dx = np.round(periodic_noise(n, seed + 1, 8, 60, 0.7) * amp_px).astype(int)
    i = (np.arange(n)[:, None] + dy) % n
    j = (np.arange(n)[None, :] + dx) % n
    return img[i, j]


def crack_lines(size: int, seed: int, count: int, width_px: float, keep: float) -> np.ndarray:
    """Branching hairline cracks: warped Voronoi edges, gated by noise. keep = fraction kept."""
    edge, _ = voronoi_edges(size, seed, count)
    edge = warp(edge, seed + 1, size / 300.0)
    line = 1.0 - smoothstep(0.0, width_px / size, edge)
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


# ---------------------------------------------------------------- bare shell (stripped / exposed)
def tie_holes(u: np.ndarray, v: np.ndarray, cols: int, rows: int, per_panel_v: tuple,
              radius_m: tuple, tile_m: tuple) -> tuple[np.ndarray, np.ndarray]:
    """Form tie holes on a panel grid: one column per panel (centre), rows at the given
    fractions of the panel height. Returns (hole, ring) in 0..1. radius_m = (hole, ring)."""
    lu = (u * cols) % 1.0 - 0.5
    pu = lu * tile_m[0] / cols
    hole = np.zeros_like(u)
    ring = np.zeros_like(u)
    for fv in per_panel_v:
        lv = (v * rows - fv) % 1.0
        lv = np.minimum(lv, 1.0 - lv)
        d = np.sqrt(pu ** 2 + (lv * tile_m[1] / rows) ** 2)
        hole = np.maximum(hole, 1.0 - smoothstep(radius_m[0] * 0.7, radius_m[0], d))
        ring = np.maximum(ring, 1.0 - smoothstep(radius_m[1] * 0.6, radius_m[1], d))
    return hole, np.clip(ring - hole, 0, 1)


def bare_wall(size: int = 2048, seed: int = 301) -> dict:
    """RC wall after strip-out (finishes removed, or never finished and aged).
    Tile = 2.8 m x one floor (v = 0 at the floor). Form concrete with four 0.7 m form panels,
    tie holes, leftover gypsum / skim coat and adhesive in patches, marks of the removed stud
    tracks every 0.47 m (dark adhesive dabs, screw holes), a mortar-filled conduit chase, water
    streaks from the slab and dirt at the floor. Alpha = residue (tintable), 0 = bare concrete."""
    u, v = uv_grid(size)
    z = v * FLOOR_HEIGHT
    ceil_v = CEILING_HEIGHT / FLOOR_HEIGHT
    low = periodic_noise(size, seed, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 1, 10, 80, 0.8)
    pores = smoothstep(2.3, 2.7, periodic_noise(size, seed + 2, 300, 900, 0.0))

    joint_v = joint_profile(u, 4, 0.0012, 0.001)                     # 0.7 m form panels
    joint_h = np.exp(-((z - 1.2) / 0.006) ** 2) + np.exp(-((z - 2.4) / 0.006) ** 2)
    hole, ring = tie_holes(u, v, 4, 1, (0.12, 0.5, 0.86), (0.014, 0.03), (MODULE_WIDTH, FLOOR_HEIGHT))
    pid = np.floor(u * 4).astype(int)
    panel_tone = rng(seed + 3).normal(0, 0.018, 4)[pid]
    lum = 0.56 + panel_tone + low * 0.025 + mid * 0.02 - pores * 0.12
    concrete = lum[..., None] * np.array([1.0, 0.99, 0.965])

    # Removed stud tracks: narrow vertical bands with adhesive dabs and screw holes.
    studs = 6
    band = joint_profile(u + 0.5 / studs / 2, studs, 0.008, 0.002)
    dabs = smoothstep(0.6, 1.2, periodic_noise(size, seed + 4, 20, 60, 0.6)) * band
    screws = smoothstep(2.0, 2.4, periodic_noise(size, seed + 5, 200, 500, 0.0)) * band
    # Leftover gypsum / skim: big patches, clinging more near the stud bands and the ceiling.
    stick = blur(band, 12) * 1.2 + smoothstep(ceil_v - 0.15, ceil_v, v) * 0.6
    sheets = anisotropic_noise(size, seed + 6, 14, 3) * 0.8 + periodic_noise(size, seed + 14, 2, 12, 1.0) * 0.6
    res_field = sheets + periodic_noise(size, seed + 7, 30, 160, 0.6) * 0.25 + stick
    residue = smoothstep(1.25, 1.4, res_field) * (1.0 - band * 0.8)
    res_rgb = (0.80 + periodic_noise(size, seed + 8, 8, 60, 0.8)[..., None] * 0.03) * np.array([1.0, 0.99, 0.95])

    # Conduit chase cut into the wall, filled with rough mortar (u ~ 0.83, floor to ceiling).
    cu = np.abs(((u - 0.83 + 0.5) % 1.0) - 0.5) * MODULE_WIDTH
    chase = (1.0 - smoothstep(0.03, 0.04, cu)) * smoothstep(0.25, 0.3, z) * (z < CEILING_HEIGHT)
    mortar = (0.64 + periodic_noise(size, seed + 9, 80, 300, 0.3)[..., None] * 0.04) * np.array([1.0, 0.98, 0.94])

    rgb = concrete * (1.0 - residue[..., None]) + res_rgb * residue[..., None]
    rgb = rgb * (1.0 - chase[..., None]) + mortar * chase[..., None]
    rgb *= 1.0 - (joint_v + joint_h)[..., None] * 0.25
    rgb = rgb * (1.0 - ring[..., None] * 0.1) * (1.0 - hole[..., None] * 0.55)
    rgb *= 1.0 - dabs[..., None] * np.array([0.45, 0.47, 0.5])
    rgb *= 1.0 - screws[..., None] * 0.6
    rust = band * smoothstep(0.8, 1.6, periodic_noise(size, seed + 10, 4, 30, 1.0))
    rgb *= 1.0 - rust[..., None] * np.array([0.05, 0.18, 0.32])

    streak = np.clip(anisotropic_noise(size, seed + 11, 70, 2.5) * 0.5 + 0.1, 0, 1)
    wet = streak * smoothstep(0.5, 0.0, ceil_v - v) * smoothstep(0.6, 1.4, periodic_noise(size, seed + 12, 2, 10, 1.0))
    dirt = np.exp(-z / 0.15) * 0.35
    cracks = crack_lines(size, seed + 13, 12, 1.4, 0.35)
    rgb *= (1.0 - wet[..., None] * np.array([0.22, 0.24, 0.26])) * (1.0 - dirt[..., None])
    rgb *= 1.0 - cracks[..., None] * 0.5
    bc = np.concatenate([np.clip(rgb, 0, 1), residue[..., None]], -1)

    h = residue * 0.25 + low * 0.03 - pores * 0.3 - (joint_v + joint_h) * 0.2 + ring * 0.05 \
        - hole * 0.5 - chase * 0.15 + chase * mid * 0.05 + dabs * 0.1 - screws * 0.4 - cracks * 0.7
    rough = 0.84 + residue * 0.08 - wet * 0.15 + chase * 0.06
    ao = 1.0 - hole * 0.4 - cracks * 0.4 - pores * 0.25 - (joint_v + joint_h) * 0.2
    return pack_maps(bc, h, 2.0, rough, np.clip(ao, 0.3, 1))


def bare_soffit(size: int = 2048, seed: int = 321) -> dict:
    """Underside of an RC slab with the ceiling removed. Tile 2.4 m: 0.6 x 1.2 m form panels
    (grout bleed at the joints, per-panel tone), anchor inserts left by the ceiling hangers
    (rust halos), pale lines where the ceiling joists were, leak stains and fine pores."""
    u, v = uv_grid(size)
    cols, rows = 4, 2
    joint = np.maximum(joint_profile(u, cols, 0.0012, 0.0008), joint_profile(v, rows, 0.0012, 0.0008))
    bleed = np.maximum(joint_profile(u, cols, 0.006, 0.006), joint_profile(v, rows, 0.006, 0.006)) - joint
    bleed *= smoothstep(-0.2, 0.8, periodic_noise(size, seed, 6, 40, 0.8))
    pid = (np.floor(u * cols) + np.floor(v * rows) * cols).astype(int)
    tone = rng(seed + 1).normal(0, 0.02, cols * rows)[pid]
    low = periodic_noise(size, seed + 2, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 3, 10, 80, 0.8)
    pores = smoothstep(2.2, 2.6, periodic_noise(size, seed + 4, 300, 900, 0.0))
    lum = 0.60 + tone + low * 0.025 + mid * 0.015 - pores * 0.12
    rgb = lum[..., None] * np.array([1.0, 0.99, 0.97])
    rgb *= 1.0 - bleed[..., None] * 0.12
    rgb *= 1.0 - joint[..., None] * 0.3

    # Former ceiling joists every 0.6 m along u (pale strips), hanger anchors on a 0.6 x 1.2 grid.
    joist = joint_profile(u + 0.125, cols, 0.016, 0.008) * (0.6 + 0.4 * smoothstep(-1.0, 1.0, periodic_noise(size, seed + 5, 1, 6, 1.0)))
    rgb = rgb * (1.0 - joist[..., None] * 0.14) + np.array([0.80, 0.79, 0.76]) * joist[..., None] * 0.14
    au = ((u + 0.125) * cols) % 1.0 - 0.5
    av = (v * rows * 2 + 0.25) % 1.0 - 0.5
    d = np.sqrt((au * 0.6) ** 2 + (av * 0.6) ** 2)
    anchor = 1.0 - smoothstep(0.006, 0.009, d)
    halo = (1.0 - smoothstep(0.01, 0.05, d)) * (1.0 - anchor) * \
        smoothstep(0.0, 1.0, periodic_noise(size, seed + 6, 2, 12, 1.0))
    rgb *= 1.0 - halo[..., None] * np.array([0.04, 0.14, 0.26])
    rgb = rgb * (1.0 - anchor[..., None]) + np.array([0.25, 0.22, 0.2]) * anchor[..., None]

    leak_f = periodic_noise(size, seed + 7, 2, 14, 1.0)
    leak = smoothstep(1.7, 2.1, leak_f)
    leak_rim = np.clip(smoothstep(1.6, 1.75, leak_f) - leak, 0, 1)
    rgb *= (1.0 - leak[..., None] * np.array([0.05, 0.07, 0.10])) * (1.0 - leak_rim[..., None] * np.array([0.10, 0.12, 0.15]))
    cracks = crack_lines(size, seed + 8, 10, 1.3, 0.3)
    rgb *= 1.0 - cracks[..., None] * 0.45

    h = joint * 0.35 + bleed * 0.05 + tone * 0.6 + low * 0.03 - pores * 0.3 - anchor * 0.3 - cracks * 0.7
    rough = 0.82 - leak * 0.1 - anchor * 0.3
    ao = 1.0 - pores * 0.25 - cracks * 0.4 - anchor * 0.3
    return pack_maps(rgb, h, 2.0, rough, np.clip(ao, 0.4, 1))


def bare_screed(size: int = 2048, seed: int = 341) -> dict:
    """Cement mortar floor after the vinyl / adhesive was scraped off. Tile 3 m. Black adhesive
    left in comb-trowel ridges inside irregular patches, scrape marks, pale patch repairs,
    dust drifts and shrinkage cracks."""
    u, v = uv_grid(size)
    low = periodic_noise(size, seed, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 1, 10, 80, 0.8)
    sand = periodic_noise(size, seed + 2, 250, 800, 0.0)
    lum = 0.62 + low * 0.03 + mid * 0.02 + sand * 0.012
    rgb = lum[..., None] * np.array([1.0, 0.985, 0.955])

    # Comb ridges: periodic sinusoid (integer wave vector) warped into arcs.
    warp = periodic_noise(size, seed + 3, 1, 6, 1.0) * 1.6
    comb = 0.5 + 0.5 * np.sin(2 * np.pi * (36 * u + 14 * v) + warp * 4.0)
    patch = smoothstep(1.4, 1.8, periodic_noise(size, seed + 4, 2, 10, 1.1) + mid * 0.15)
    glue = patch * smoothstep(0.3, 0.75, comb) * smoothstep(-0.8, 0.4, periodic_noise(size, seed + 5, 15, 80, 0.6))
    film = patch * 0.6
    rgb *= 1.0 - film[..., None] * 0.22
    rgb = rgb * (1.0 - glue[..., None] * 0.35) + np.array([0.14, 0.13, 0.12]) * glue[..., None] * 0.35

    scrape = smoothstep(0.6, 1.8, np.abs(anisotropic_noise(size, seed + 6, 120, 6)))
    rgb *= 1.0 + scrape[..., None] * 0.06
    repair = smoothstep(1.9, 2.0, periodic_noise(size, seed + 7, 3, 14, 1.0))
    rgb = rgb * (1.0 - repair[..., None] * 0.6) + np.array([0.64, 0.63, 0.60]) * repair[..., None] * 0.6
    dust = smoothstep(0.2, 1.6, periodic_noise(size, seed + 8, 2, 16, 1.0)) * 0.5
    rgb = rgb * (1.0 - dust[..., None] * 0.25) + np.array([0.66, 0.64, 0.6]) * dust[..., None] * 0.25
    shrink = crack_lines(size, seed + 9, 14, 1.5, 0.45)
    rgb *= 1.0 - shrink[..., None] * 0.5

    h = low * 0.04 + sand * 0.02 + glue * 0.15 + film * 0.03 + repair * 0.05 - shrink * 0.8
    rough = 0.86 - glue * 0.35 - film * 0.1 + dust * 0.06
    ao = 1.0 - shrink * 0.4
    return pack_maps(np.clip(rgb, 0, 1), h, 2.0, rough, ao)


def exposed_concrete(size: int = 2048, seed: int = 361) -> dict:
    """Fair-faced (exposed) concrete for columns, core walls and slab edges. Tile 2.4 m:
    0.6 x 1.2 m form panels with crisp joints and cone tie holes, per-panel tone, bug holes,
    efflorescence and dark streaks running down from the holes (aged)."""
    u, v = uv_grid(size)
    cols, rows = 4, 2
    joint = np.maximum(joint_profile(u, cols, 0.001, 0.0006), joint_profile(v, rows, 0.001, 0.0006))
    hole, ring = tie_holes(u, v, cols, rows, (0.25, 0.75), (0.012, 0.022), (2.4, 2.4))
    pid = (np.floor(u * cols) + np.floor(v * rows) * cols).astype(int)
    tone = rng(seed).normal(0, 0.022, cols * rows)[pid]
    low = periodic_noise(size, seed + 1, 1, 8, 1.3)
    mid = periodic_noise(size, seed + 2, 10, 80, 0.8)
    cloud = periodic_noise(size, seed + 3, 4, 30, 1.0)
    bug = smoothstep(2.3, 2.6, periodic_noise(size, seed + 4, 150, 450, 0.2))
    lum = 0.63 + tone + low * 0.02 + mid * 0.012 + cloud * 0.012 - bug * 0.2
    rgb = lum[..., None] * np.array([1.0, 0.995, 0.98])
    rgb *= 1.0 - joint[..., None] * 0.3
    rgb = rgb * (1.0 - ring[..., None] * 0.08)
    rgb = rgb * (1.0 - hole[..., None]) + np.array([0.38, 0.37, 0.36]) * hole[..., None]

    # Streaks below the tie holes (v up = image up): smear the hole mask downward.
    streak_src = blur(np.maximum(hole, ring), 2)
    trail = np.zeros_like(u)
    for k in range(1, 40):
        trail = np.maximum(trail, np.roll(streak_src, k * 6, axis=0) * (1.0 - k / 40.0))
    efflo = trail * smoothstep(-0.2, 0.8, periodic_noise(size, seed + 5, 2, 12, 1.0))
    dark = np.clip(anisotropic_noise(size, seed + 6, 60, 2.5) * 0.5, 0, 1) * \
        smoothstep(0.4, 1.4, periodic_noise(size, seed + 7, 2, 8, 1.0))
    rgb = rgb * (1.0 - efflo[..., None] * 0.25) + np.array([0.84, 0.84, 0.82]) * efflo[..., None] * 0.25
    rgb *= 1.0 - dark[..., None] * 0.18
    cracks = crack_lines(size, seed + 8, 8, 1.2, 0.25)
    rgb *= 1.0 - cracks[..., None] * 0.45

    h = tone * 0.5 + low * 0.02 - joint * 0.2 - bug * 0.35 - hole * 0.6 + ring * 0.04 - cracks * 0.7
    rough = 0.72 + cloud * 0.03 + efflo * 0.1 - dark * 0.08
    ao = 1.0 - hole * 0.5 - bug * 0.3 - cracks * 0.4
    return pack_maps(np.clip(rgb, 0, 1), h, 2.0, rough, np.clip(ao, 0.3, 1))


# ---------------------------------------------------------------- doors / windows / trim
def wood_grain_film(size: int = 2048, seed: int = 401) -> dict:
    """Printed wood-grain PVC film (cherry tone) of old flat doors, frames and mouldings.
    Tile 1.2 x 2.4 m, grain along v. Alpha = film (0 = peeled, MDF showing)."""
    u, v = uv_grid(size)
    warp = periodic_noise(size, seed, 1, 4, 1.4) * 0.9 + periodic_noise(size, seed + 1, 4, 20, 0.8) * 0.05
    r = (u * 46 + warp) % 1.0
    late = smoothstep(0.6, 0.85, r) * (1.0 - smoothstep(0.88, 1.0, r))
    streak = anisotropic_noise(size, seed + 8, 160, 3)
    pores = anisotropic_noise(size, seed + 2, 300, 8)
    figure = periodic_noise(size, seed + 3, 2, 10, 1.0)
    base = np.array([0.50, 0.29, 0.17])
    rgb = base * (1.0 - late[..., None] * 0.2) * (1.0 + figure[..., None] * 0.04 + streak[..., None] * 0.03)
    rgb *= 1.0 - np.clip(pores, 0, None)[..., None] * 0.05

    peel = smoothstep(2.85, 2.95, periodic_noise(size, seed + 4, 3, 20, 1.0))
    scratch = smoothstep(0.88, 1.0, np.abs(anisotropic_noise(size, seed + 5, 4, 500)) / 3.0)
    grime = smoothstep(0.4, 1.8, periodic_noise(size, seed + 6, 3, 20, 1.0))
    mdf = np.array([0.62, 0.50, 0.36]) * (1.0 + periodic_noise(size, seed + 7, 100, 400, 0.2)[..., None] * 0.04)
    rgb = rgb * (1.0 + scratch[..., None] * 0.35) * (1.0 - grime[..., None] * 0.12)
    rgb = rgb * (1.0 - peel[..., None]) + mdf * peel[..., None]
    bc = np.concatenate([np.clip(rgb, 0, 1), (1.0 - peel)[..., None]], -1)
    h = late * 0.02 + pores * 0.01 - peel * 0.15 - scratch * 0.08
    rough = 0.42 + grime * 0.2 + scratch * 0.2 + peel * 0.45
    return pack_maps(bc, h, 1.5, rough, 1.0 - peel * 0.2)


def sash_finish(size: int = 1024, seed: int = 421) -> dict:
    """Neutral factory finish for PVC sashes, trim and aluminium (tinted per material):
    orange peel, yellowing, dirt, scratches and oxidation specks. Tile 1 m."""
    peel = periodic_noise(size, seed, 150, 500, 0.3)
    lum = 0.90 + periodic_noise(size, seed + 1, 2, 12, 1.0) * 0.015
    rgb = lum[..., None] * np.array([1.0, 0.99, 0.96])
    dirt = smoothstep(0.5, 2.0, periodic_noise(size, seed + 2, 3, 25, 1.0)) * 0.12
    specks = smoothstep(2.2, 2.5, periodic_noise(size, seed + 3, 60, 250, 0.3))
    scratch = np.maximum(np.abs(anisotropic_noise(size, seed + 4, 500, 4)), np.abs(anisotropic_noise(size, seed + 5, 4, 500)))
    scratch = smoothstep(0.88, 1.0, scratch / 3.0)
    rgb = rgb * (1.0 - dirt[..., None]) + np.array([0.55, 0.50, 0.42]) * dirt[..., None]
    rgb *= (1.0 - specks[..., None] * 0.3) * (1.0 - scratch[..., None] * 0.12)
    h = peel * 0.01 - scratch * 0.05 - specks * 0.05
    rough = 0.38 + dirt * 0.6 + scratch * 0.2 + specks * 0.2
    return pack_maps(np.clip(rgb, 0, 1), h, 1.0, rough, 1.0 - specks * 0.2)


def _glass(size: int, seed: int, tint) -> tuple[np.ndarray, np.ndarray]:
    """Shared glass grime: returns (rgba, dirt). Alpha = opacity (glass base + dirt)."""
    film = 0.04 + smoothstep(-0.5, 1.5, periodic_noise(size, seed, 1, 6, 1.2)) * 0.10
    f = periodic_noise(size, seed + 1, 40, 160, 0.4)
    spot = smoothstep(2.0, 2.2, f)
    rim = np.clip(smoothstep(1.85, 2.0, f) - spot, 0, 1)
    drips = np.clip(anisotropic_noise(size, seed + 2, 120, 3) * 0.5, 0, 1) * \
        smoothstep(0.2, 1.4, periodic_noise(size, seed + 3, 2, 10, 1.0))
    specks = smoothstep(2.6, 2.9, periodic_noise(size, seed + 4, 300, 900, 0.0))
    dirt = np.clip(film + rim * 0.3 + spot * 0.06 + drips * 0.18 + specks * 0.5, 0, 0.9)
    k = smoothstep(0.0, 0.3, dirt)[..., None]
    rgb = np.array(tint) * (1.0 - k) + np.array([0.50, 0.47, 0.42]) * k
    alpha = np.clip(0.10 + dirt * 0.85, 0, 0.95)
    return np.concatenate([rgb, alpha[..., None]], -1), dirt


def glass_grime(size: int = 2048, seed: int = 441) -> dict:
    """Window glass: dirt film, water spots with rims, drip streaks and specks. Alpha =
    opacity for an alpha-blended material (clean glass ~0.1). Tile 1.5 m."""
    bc, dirt = _glass(size, seed, (0.80, 0.88, 0.88))
    return pack_maps(bc, dirt * 0.05, 1.0, np.clip(0.04 + dirt * 0.9, 0, 1), np.ones_like(dirt))


def glass_cracked(size: int = 2048, seed: int = 461) -> dict:
    """Damaged glass: the grime of glass_grime plus spider-web fractures around three
    impact points (radial cracks + broken concentric rings, crushed centre). Tile 1.5 m."""
    bc, dirt = _glass(size, seed - 20, (0.80, 0.88, 0.88))
    u, v = uv_grid(size)
    wob = periodic_noise(size, seed, 10, 60, 0.7)
    gate = periodic_noise(size, seed + 1, 6, 40, 0.8)
    crack = np.zeros_like(u)
    for k, (px, py) in enumerate(rng(seed + 2).random((3, 2))):
        dx = (u - px + 0.5) % 1.0 - 0.5
        dy = (v - py + 0.5) % 1.0 - 0.5
        r = np.sqrt(dx * dx + dy * dy)
        th = np.arctan2(dy, dx)
        rays = 11 + k * 3
        a = th * rays / (2 * np.pi) + wob * 0.15 + rng(seed + 3 + k).random()
        d_ang = np.abs(a - np.round(a)) * (2 * np.pi / rays) * r
        reach = 0.22 + 0.06 * k
        ray = (1.0 - smoothstep(0.0006, 0.0014, d_ang)) * (1.0 - smoothstep(reach * 0.7, reach, r))
        spacing = 0.035 + 0.01 * k
        rd = np.abs(((r + wob * 0.004) / spacing) % 1.0 - 0.5) * spacing
        ring = (1.0 - smoothstep(0.0006, 0.0014, np.abs(rd - spacing * 0.5))) * smoothstep(0.2, 0.6, gate) * \
            (1.0 - smoothstep(reach * 0.5, reach * 0.8, r)) * smoothstep(0.01, 0.02, r)
        crush = 1.0 - smoothstep(0.006, 0.014, r)
        crack = np.maximum(crack, np.maximum(np.maximum(ray, ring), crush))
    col = np.array([0.90, 0.93, 0.93])
    bc[..., :3] = bc[..., :3] * (1.0 - crack[..., None]) + col * crack[..., None]
    bc[..., 3] = np.maximum(bc[..., 3], crack * 0.85)
    h = dirt * 0.05 - crack * 0.4
    return pack_maps(bc, h, 2.0, np.clip(0.04 + dirt * 0.9 + crack * 0.5, 0, 1), 1.0 - crack * 0.2)


def pattern_glass(size: int = 1024, seed: int = 481) -> dict:
    """Obscure patterned glass of bathroom doors: offset rows of shallow domes with jittered
    size, translucent (alpha ~0.6). Tile 0.6 m."""
    u, v = uv_grid(size)
    cols, rows = 16, 18
    lv = v * rows
    j = np.floor(lv)
    di = (u * cols - 0.5 * (j % 2)) % 1.0 - 0.5
    dj = lv % 1.0 - 0.5
    d = np.sqrt(di ** 2 + (dj * cols / rows * 0.6 / 0.6) ** 2)
    jitter = 0.42 + periodic_noise(size, seed, 8, 40, 0.6) * 0.04
    dome = np.clip(1.0 - (d / jitter) ** 2, 0, 1)
    fine = periodic_noise(size, seed + 1, 80, 300, 0.4)
    bc, dirt = _glass(size, seed + 2, (0.86, 0.89, 0.89))
    bc[..., :3] = bc[..., :3] * 0.4 + np.array([0.86, 0.89, 0.89]) * 0.6
    bc[..., 3] = np.clip(0.55 + dome * 0.08 + dirt * 0.15, 0, 0.95)
    h = dome * 0.5 + fine * 0.03
    return pack_maps(bc, h, 3.0, np.clip(0.12 + dirt * 0.6, 0, 1), np.ones_like(u))


# ---------------------------------------------------------------- shader masks
def crack_mask(size: int = 2048, seed: int = 251) -> dict:
    """Damage overlay for the interior shader. Single channel: crack strength scaled by a
    per-cell reveal order, so the shader shows more cracks as `damage` rises
    (visible where mask > 1 - damage). Tile 2 m."""
    big_edge, cell = voronoi_edges(size, seed, 18)
    small = crack_lines(size, seed + 1, 60, 1.3, 0.6)
    big_edge = warp(big_edge, seed + 2, size / 250.0)
    big = 1.0 - smoothstep(0.0, 2.6 / size, big_edge)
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
    "BareWall": (bare_wall, (MODULE_WIDTH, FLOOR_HEIGHT), 2048),
    "BareSoffit": (bare_soffit, (2.4, 2.4), 2048),
    "BareScreed": (bare_screed, (3.0, 3.0), 2048),
    "ExposedConcrete": (exposed_concrete, (2.4, 2.4), 2048),
    "WoodGrainFilm": (wood_grain_film, (1.2, 2.4), 2048),
    "SashFinish": (sash_finish, (1.0, 1.0), 1024),
    "GlassGrime": (glass_grime, (1.5, 1.5), 2048),
    "GlassCracked": (glass_cracked, (1.5, 1.5), 2048),
    "PatternGlass": (pattern_glass, (0.6, 0.6), 1024),
    "Cracks": (crack_mask, (2.0, 2.0), 2048),
    "GrimeMacro": (grime_macro, (8.0, 8.0), 1024),
}
