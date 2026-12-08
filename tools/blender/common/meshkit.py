"""bpy mesh helpers shared by the Blender kit build scripts.

MeshBuilder collects quads with a material name per face; make_object turns it into a
Blender mesh with box-projected UVs (scaled per material texture tile) and welded vertices.
Coordinates: Blender Z up, 1 unit = 1 m.
"""

from __future__ import annotations

import math
from typing import Callable

import bmesh
import bpy


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def new_collection(name: str, parent: bpy.types.Collection) -> bpy.types.Collection:
    col = bpy.data.collections.new(name)
    parent.children.link(col)
    return col


class MeshBuilder:
    """Quads with per-face material. Box faces are wound counter-clockwise from outside."""

    def __init__(self) -> None:
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[list[int], str]] = []

    def quad(self, pts, mat: str) -> None:
        base = len(self.verts)
        self.verts.extend(pts)
        self.faces.append(([base, base + 1, base + 2, base + 3], mat))

    def box(self, x0, x1, y0, y1, z0, z1, mat: str, skip: tuple = ()) -> None:
        f = {
            "-y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "+y": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
            "-x": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
            "+x": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "-z": [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)],
            "+z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
        }
        for key, pts in f.items():
            if key not in skip:
                self.quad(pts, mat)

    def skin(self, x0, x1, z0, z1, y_front, y_back, mat: str, openings=(), reveal_to=None,
             sides: tuple = ("-x", "+x", "-z", "+z")) -> None:
        """Front face of a cladding slab with rectangular openings, its outer edges and
        the reveals (jambs) of each opening down to reveal_to. No back face (hidden)."""
        xs = sorted({x0, x1, *[o[0] for o in openings], *[o[1] for o in openings]})
        zs = sorted({z0, z1, *[o[2] for o in openings], *[o[3] for o in openings]})
        for i in range(len(xs) - 1):
            for j in range(len(zs) - 1):
                cx, cz = (xs[i] + xs[i + 1]) * 0.5, (zs[j] + zs[j + 1]) * 0.5
                if any(o[0] < cx < o[1] and o[2] < cz < o[3] for o in openings):
                    continue
                a, b, c, e = xs[i], xs[i + 1], zs[j], zs[j + 1]
                self.quad([(a, y_front, c), (b, y_front, c), (b, y_front, e), (a, y_front, e)], mat)
        yf, yb = y_front, y_back
        if "-x" in sides:
            self.quad([(x0, yb, z0), (x0, yf, z0), (x0, yf, z1), (x0, yb, z1)], mat)
        if "+x" in sides:
            self.quad([(x1, yf, z0), (x1, yb, z0), (x1, yb, z1), (x1, yf, z1)], mat)
        if "-z" in sides:
            self.quad([(x0, yb, z0), (x1, yb, z0), (x1, yf, z0), (x0, yf, z0)], mat)
        if "+z" in sides:
            self.quad([(x0, yf, z1), (x1, yf, z1), (x1, yb, z1), (x0, yb, z1)], mat)
        rt = y_back if reveal_to is None else reveal_to
        for ox0, ox1, oz0, oz1 in openings:
            self.quad([(ox0, yf, oz0), (ox0, rt, oz0), (ox0, rt, oz1), (ox0, yf, oz1)], mat)  # +x
            self.quad([(ox1, rt, oz0), (ox1, yf, oz0), (ox1, yf, oz1), (ox1, rt, oz1)], mat)  # -x
            self.quad([(ox0, yf, oz0), (ox1, yf, oz0), (ox1, rt, oz0), (ox0, rt, oz0)], mat)  # +z
            self.quad([(ox0, rt, oz1), (ox1, rt, oz1), (ox1, yf, oz1), (ox0, yf, oz1)], mat)  # -z

    def extrude_x(self, profile, x0: float, x1: float, mat: str, inside=(0.0, 0.0),
                  cap_close=None) -> None:
        """Extrude an open (y, z) polyline along x from x0 to x1 (mouldings, trim).
        Faces are wound away from the `inside` point (e.g. a point in the wall / ceiling).
        cap_close: extra (y, z) points that close the profile into an end-cap polygon
        (the corner behind the moulding); None = no end caps."""
        for (ya, za), (yb, zb) in zip(profile, profile[1:]):
            pts = [(x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)]
            ny, nz = -(zb - za), (yb - ya)                     # normal of the (A, B, C, D) order
            my, mz = (ya + yb) * 0.5 - inside[0], (za + zb) * 0.5 - inside[1]
            self.quad(pts if ny * my + nz * mz > 0 else pts[::-1], mat)
        if cap_close is None:
            return
        poly = list(profile) + list(cap_close)
        area = sum(y0 * z1 - y1 * z0 for (y0, z0), (y1, z1) in zip(poly, poly[1:] + poly[:1]))
        for x, sign in ((x0, -1.0), (x1, 1.0)):
            ring = poly if area * sign > 0 else poly[::-1]
            base = len(self.verts)
            self.verts.extend((x, y, z) for y, z in ring)
            self.faces.append((list(range(base, base + len(ring))), mat))

    def cylinder(self, p0, p1, radius: float, mat: str, sides: int = 8,
                 caps: tuple = (False, False)) -> None:
        """Prism along an axis-aligned segment p0 -> p1 (x, y or z)."""
        axis = max(range(3), key=lambda i: abs(p1[i] - p0[i]))
        a, b = [i for i in range(3) if i != axis]
        ring0, ring1 = [], []
        for k in range(sides):
            t = 2 * math.pi * (k + 0.5) / sides
            off = [0.0, 0.0, 0.0]
            off[a], off[b] = math.cos(t) * radius, math.sin(t) * radius
            ring0.append(tuple(p0[i] + off[i] for i in range(3)))
            ring1.append(tuple(p1[i] + off[i] for i in range(3)))
        flip = (p1[axis] < p0[axis]) != (axis == 1)  # keep faces wound outward
        for k in range(sides):
            n = (k + 1) % sides
            pts = [ring0[k], ring0[n], ring1[n], ring1[k]]
            self.quad(pts[::-1] if flip else pts, mat)
        for ring, cap, outward in ((ring0, caps[0], False), (ring1, caps[1], True)):
            if not cap:
                continue
            c = tuple(sum(p[i] for p in ring) / sides for i in range(3))
            for k in range(sides):
                n = (k + 1) % sides
                tri = [c, ring[k], ring[n]] if outward != flip else [c, ring[n], ring[k]]
                base = len(self.verts)
                self.verts.extend(tri)
                self.faces.append(([base, base + 1, base + 2], mat))


def assign_uvs(mesh: bpy.types.Mesh, tile_size: Callable[[str], tuple[float, float]],
               u_offset: float = 0.0) -> None:
    """Box projection in object space, scaled by each material's texture tile (meters).
    u_offset shifts u so texture joints can land on module edges."""
    uv = mesh.uv_layers.new(name="UVMap")
    mats = [m.name for m in mesh.materials]
    for poly in mesh.polygons:
        tu, tv = tile_size(mats[poly.material_index])
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if ax == 1:      # facing +-Y
                u = (co.x + u_offset) * (1 if n.y < 0 else -1)
                v = co.z
            elif ax == 0:    # facing +-X
                u = co.y * (1 if n.x > 0 else -1)
                v = co.z
            else:            # facing +-Z
                u = co.x + u_offset
                v = co.y * (1 if n.z > 0 else -1)
            uv.data[li].uv = (u / tu, v / tv)


def make_object(name: str, mb: MeshBuilder, collection: bpy.types.Collection,
                tile_size: Callable[[str], tuple[float, float]], u_offset: float = 0.0,
                smooth: bool = False) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    mat_names = list(dict.fromkeys(m for _, m in mb.faces))
    mesh.from_pydata(mb.verts, [], [f for f, _ in mb.faces])
    for m in mat_names:
        mesh.materials.append(bpy.data.materials[m])
    for poly, (_, m) in zip(mesh.polygons, mb.faces):
        poly.material_index = mat_names.index(m)
        poly.use_smooth = smooth
    mesh.update()
    assign_uvs(mesh, tile_size, u_offset)
    # Weld coincident vertices (UVs stay per loop).
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj
