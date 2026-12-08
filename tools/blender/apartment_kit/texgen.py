"""Seamless tiling PBR texture generator for the apartment facade kit.

Pure numpy (no bpy) so it can be tested and tuned on its own.
Every pattern is periodic by construction: noise is band-limited white noise
filtered in the FFT domain, and joint grids use integer counts per tile.

Each texture set returns float32 arrays in [0, 1]:
    bc  (H, W, 3) base color, sRGB-encoded values
    n   (H, W, 3) OpenGL (+Y up) tangent-space normal, encoded 0..1
    orm (H, W, 3) R = AO, G = roughness, B = metallic (Godot ORMMaterial3D)

Tile sizes (meters) are fixed by the kit grid and must match build_kit.TILE.
"""

from __future__ import annotations

import numpy as np

# Kit grid (keep in sync with scripts/core/balance.gd).
FLOOR_HEIGHT = 3.075
MODULE_WIDTH = 2.8


def _rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def periodic_noise(size: int, seed: int, freq_lo: float, freq_hi: float,
                   beta: float = 1.0) -> np.ndarray:
    """Band-limited periodic noise, normalized to mean 0 / std 1.

    freq_lo/freq_hi are in cycles per tile. beta shapes the 1/f^beta falloff.
    """
    white = _rng(seed).standard_normal((size, size))
    spec = np.fft.fft2(white)
    fy = np.fft.fftfreq(size) * size
    fx = np.fft.fftfreq(size) * size
    f = np.sqrt(fy[:, None] ** 2 + fx[None, :] ** 2)
    band = (f >= freq_lo) & (f <= freq_hi)
    amp = np.where(band, 1.0 / np.maximum(f, 1.0) ** beta, 0.0)
    out = np.real(np.fft.ifft2(spec * amp))
    out -= out.mean()
    std = out.std()
    return out / std if std > 0 else out


def anisotropic_noise(size: int, seed: int, fx_max: float, fy_max: float) -> np.ndarray:
    """Periodic noise stretched along one axis (streaks). fx/fy in cycles per tile."""
    white = _rng(seed).standard_normal((size, size))
    spec = np.fft.fft2(white)
    fy = np.abs(np.fft.fftfreq(size) * size)[:, None]
    fx = np.abs(np.fft.fftfreq(size) * size)[None, :]
    mask = np.exp(-(fx / fx_max) ** 2 - (fy / fy_max) ** 2)
    out = np.real(np.fft.ifft2(spec * mask))
    out -= out.mean()
    return out / max(out.std(), 1e-8)


def joint_profile(coord: np.ndarray, count: int, width: float, soft: float) -> np.ndarray:
    """1 at joint centers, 0 elsewhere. coord in [0,1) tile space, joints at k/count.

    width/soft are fractions of the tile.
    """
    d = np.abs(((coord * count + 0.5) % 1.0) - 0.5) / count  # distance to nearest joint
    return np.clip(1.0 - (d - width * 0.5) / max(soft, 1e-6), 0.0, 1.0)


def height_to_normal(h: np.ndarray, strength: float) -> np.ndarray:
    """Periodic central differences -> OpenGL normal map (Y+ = up in image)."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    # image row 0 is the top, so +v (up) is -row
    dy = (np.roll(h, 1, axis=0) - np.roll(h, -1, axis=0)) * 0.5
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx * inv, ny * inv, nz * inv], axis=-1)
    return (n * 0.5 + 0.5).astype(np.float32)


def _grid(size: int) -> tuple[np.ndarray, np.ndarray]:
    """u to the right, v upward (row 0 = top = v near 1)."""
    c = (np.arange(size) + 0.5) / size
    u = np.broadcast_to(c[None, :], (size, size))
    v = np.broadcast_to(c[::-1][:, None], (size, size))
    return u, v


def _pack(bc, h, strength, rough, ao, metal=0.0):
    bc = np.clip(bc, 0.0, 1.0).astype(np.float32)
    orm = np.stack([
        np.clip(ao, 0.0, 1.0),
        np.clip(rough, 0.0, 1.0),
        np.full_like(ao, metal),
    ], axis=-1).astype(np.float32)
    return {"bc": bc, "n": height_to_normal(h, strength), "orm": orm}


def panel_siding(size: int = 2048, seed: int = 11) -> dict:
    """Painted metal/ceramic facade panels. Neutral light base, tinted by material.

    Tile = 2.8 m x 3.075 m (one module x one floor): 5 horizontal joints, 1 vertical joint
    at the tile edge, so joints line up with floor lines and module edges.
    """
    u, v = _grid(size)
    joint_h = joint_profile(v, 5, 0.0035, 0.0025)
    joint_v = joint_profile(u, 1, 0.0030, 0.0020)
    joints = np.maximum(joint_h, joint_v)

    low = periodic_noise(size, seed, 1, 6, 1.2)
    grain = periodic_noise(size, seed + 1, 60, 400, 0.5)
    # Per-panel tone shift (5 strips per tile)
    strip = np.floor(v * 5).astype(int) % 5
    strip_tone = _rng(seed + 2).normal(0, 0.012, 5)[strip]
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
    return _pack(bc, h, 2.2, rough, ao)


def limestone(size: int = 2048, seed: int = 23) -> dict:
    """Lobby limestone cladding. Tile = 2.8 m x 3.075 m: 6 courses (even, so the running
    bond wraps), 2 stones per course, alternate courses offset half a stone."""
    u, v = _grid(size)
    course = np.floor(v * 6).astype(int)
    u_off = (u + (course % 2) * 0.25) % 1.0
    joint_h = joint_profile(v, 6, 0.003, 0.002)
    joint_v = joint_profile(u_off, 2, 0.0028, 0.002)
    joints = np.maximum(joint_h, joint_v)

    stone_id = course * 2 + np.floor(u_off * 2).astype(int)
    tones = _rng(seed).normal(0, 0.028, 12)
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
    return _pack(bc, h, 2.0, rough, ao)


def concrete(size: int = 2048, seed: int = 37) -> dict:
    """Raw form-finished concrete. Tile = 3.0 m x 3.0 m with 2 x 4 formwork panels
    and tie holes at panel corners."""
    u, v = _grid(size)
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
    return _pack(bc, h, 2.5, rough, ao)


# name -> (generator, tile size in meters (u, v))
TEXTURE_SETS = {
    "PanelSiding": (panel_siding, (MODULE_WIDTH, FLOOR_HEIGHT)),
    "Limestone": (limestone, (MODULE_WIDTH, FLOOR_HEIGHT)),
    "Concrete": (concrete, (3.0, 3.0)),
}


def seam_error(img: np.ndarray) -> float:
    """Max wrap-around discontinuity relative to interior neighbor differences.

    ~1.0 means the edge seam is no worse than an ordinary interior step.
    """
    interior = max(np.abs(np.diff(img, axis=0)).mean(), np.abs(np.diff(img, axis=1)).mean(), 1e-8)
    wrap = max(np.abs(img[0] - img[-1]).mean(), np.abs(img[:, 0] - img[:, -1]).mean())
    return float(wrap / interior)
