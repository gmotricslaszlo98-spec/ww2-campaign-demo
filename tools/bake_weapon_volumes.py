"""Bake each weapon's solid volume for the hand contact fix.

Run tools/dump_weapon_triangles.gd first, then this. Writes
assets/volumes/<weapon>.vol: header (origin xyz as float32, dims xyz as
int32, cell size float32) followed by one byte per cell (x fastest): how
many cells deep it is inside the weapon, 0 = outside.

A cell is solid if the surface passes through it, or if it is enclosed by
surface both along X and along Y (so openings like the trigger guard stay
empty). Needs numpy.
"""
import pathlib
import struct
import sys

import numpy as np

CELL = 0.005
ROOT = pathlib.Path(__file__).resolve().parent.parent


def bake(name):
    tris = np.fromfile(f"/tmp/{name}.tris", dtype=np.float32).reshape(-1, 3, 3).astype(np.float64)
    lo = tris.reshape(-1, 3).min(0) - CELL * 2
    hi = tris.reshape(-1, 3).max(0) + CELL * 2
    dims = np.ceil((hi - lo) / CELL).astype(int)
    solid = np.zeros(dims[::-1], dtype=bool)  # [z, y, x]
    a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
    edge = np.maximum(np.linalg.norm(b - a, axis=1), np.maximum(np.linalg.norm(c - b, axis=1), np.linalg.norm(a - c, axis=1)))
    steps = np.maximum(1, np.ceil(edge / (CELL * 0.5)).astype(int))
    for s in np.unique(steps):
        sel = steps == s
        i, j = np.meshgrid(np.arange(s + 1), np.arange(s + 1), indexing="ij")
        keep = i + j <= s
        u = (i[keep] / s)[None, :, None]
        v = (j[keep] / s)[None, :, None]
        pa, pb, pc = a[sel][:, None], b[sel][:, None], c[sel][:, None]
        pts = (pa + (pb - pa) * u + (pc - pa) * v).reshape(-1, 3)
        q = np.floor((pts - lo) / CELL).astype(int)
        ok = np.all((q >= 0) & (q < dims), axis=1)
        q = q[ok]
        solid[q[:, 2], q[:, 1], q[:, 0]] = True

    def enclosed(axis):
        n = solid.shape[axis]
        idx = np.arange(n).reshape([-1 if k == axis else 1 for k in range(3)])
        any_ = solid.any(axis=axis, keepdims=True)
        first = np.where(any_, np.argmax(solid, axis=axis).reshape(any_.shape), n)
        last = np.where(any_, n - 1 - np.argmax(np.flip(solid, axis=axis), axis=axis).reshape(any_.shape), -1)
        return (idx > first) & (idx < last)

    full = solid | (enclosed(2) & enclosed(1))
    depth = np.zeros(full.shape, dtype=np.uint8)
    frontier = ~full
    unset = full.copy()
    k = 0
    while unset.any() and k < 255:
        k += 1
        grown = np.zeros_like(frontier)
        for ax in range(3):
            for sh in (1, -1):
                grown |= np.roll(frontier, sh, axis=ax)
        new = grown & unset
        if not new.any():
            break
        depth[new] = k
        unset &= ~new
        frontier = new
    out = ROOT / "assets" / "volumes"
    out.mkdir(parents=True, exist_ok=True)
    with open(out / f"{name}.vol", "wb") as f:
        f.write(struct.pack("<3f3if", *lo, *dims, CELL))
        f.write(depth.tobytes())
    print(name, "dims", dims.tolist(), "solid cells", int(full.sum()), "max depth", int(depth.max()))


for n in sys.argv[1:] or ["kar98k", "m1_garand", "thompson_m1a1", "mp40"]:
    bake(n)
