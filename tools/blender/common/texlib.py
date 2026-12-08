"""Shared numpy helpers for seamless tiling PBR textures (no bpy).

Every pattern is periodic by construction: noise is band-limited white noise
filtered in the FFT domain, and joint grids use integer counts per tile.

Texture set functions return float32 arrays in [0, 1]:
    bc  (H, W, 3 or 4) base color, sRGB-encoded values (optional alpha mask)
    n   (H, W, 3) OpenGL (+Y up) tangent-space normal, encoded 0..1
    orm (H, W, 3) R = AO, G = roughness, B = metallic (Godot ORMMaterial3D)
"""

from __future__ import annotations

import numpy as np

def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def periodic_noise(size: int, seed: int, freq_lo: float, freq_hi: float,
                   beta: float = 1.0) -> np.ndarray:
    """Band-limited periodic noise, normalized to mean 0 / std 1.

    freq_lo/freq_hi are in cycles per tile. beta shapes the 1/f^beta falloff.
    """
    white = rng(seed).standard_normal((size, size))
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
    white = rng(seed).standard_normal((size, size))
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


def uv_grid(size: int) -> tuple[np.ndarray, np.ndarray]:
    """u to the right, v upward (row 0 = top = v near 1)."""
    c = (np.arange(size) + 0.5) / size
    u = np.broadcast_to(c[None, :], (size, size))
    v = np.broadcast_to(c[::-1][:, None], (size, size))
    return u, v


def pack_maps(bc, h, strength, rough, ao, metal=0.0):
    bc = np.clip(bc, 0.0, 1.0).astype(np.float32)
    orm = np.stack([
        np.clip(ao, 0.0, 1.0),
        np.clip(rough, 0.0, 1.0),
        np.full_like(ao, metal),
    ], axis=-1).astype(np.float32)
    return {"bc": bc, "n": height_to_normal(h, strength), "orm": orm}


def seam_error(img: np.ndarray) -> float:
    """Max wrap-around discontinuity relative to interior neighbor differences.

    ~1.0 means the edge seam is no worse than an ordinary interior step.
    """
    interior = max(np.abs(np.diff(img, axis=0)).mean(), np.abs(np.diff(img, axis=1)).mean(), 1e-8)
    wrap = max(np.abs(img[0] - img[-1]).mean(), np.abs(img[:, 0] - img[:, -1]).mean())
    return float(wrap / interior)
