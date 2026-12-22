#!/usr/bin/env python3
"""Create deterministic, hand-authored PBR fallback textures for Bodycam 10-31.
No generative-AI imagery or third-party images are used.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import zoom, gaussian_filter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "generated"
SIZE = 768
RNG = np.random.default_rng(1031)


def noise(scale: int, size: int = SIZE) -> np.ndarray:
    grid = RNG.random((scale, scale), dtype=np.float32)
    z = zoom(grid, (size / scale, size / scale), order=3)
    return z[:size, :size]


def fbm(octaves=(5, 11, 23, 47, 95), weights=(.42, .25, .16, .11, .06)):
    a = np.zeros((SIZE, SIZE), dtype=np.float32)
    for s, w in zip(octaves, weights):
        a += (noise(s) - .5) * w
    std = float(a.std()) or 1.0
    return np.clip(.5 + a / (std * 2.4), 0, 1)


def make_height(name: str) -> tuple[np.ndarray, np.ndarray]:
    n = fbm()
    fine = noise(220)
    h = .48 + (n - .5) * .28 + (fine - .5) * .12
    rgb = np.zeros((SIZE, SIZE, 3), dtype=np.float32)

    if name == "asphalt":
        grain = noise(300)
        h += (grain - .5) * .06
        base = np.array([42, 46, 49], dtype=np.float32)
        shade = (n - .5) * 34 + (grain - .5) * 28
        rgb[:] = base + shade[..., None]
        # Fine stone aggregate and a few hairline cracks.
        rgb += ((noise(500) - .5) * 15)[..., None]
        crack = Image.new("L", (SIZE, SIZE), 0)
        d = ImageDraw.Draw(crack)
        for _ in range(24):
            x, y = int(RNG.integers(0, SIZE)), int(RNG.integers(0, SIZE))
            pts = [(x, y)]
            for _ in range(int(RNG.integers(3, 8))):
                x += int(RNG.integers(-35, 36)); y += int(RNG.integers(8, 55))
                pts.append((x, y))
            d.line(pts, fill=190, width=1)
        c = np.asarray(crack, dtype=np.float32) / 255
        rgb -= c[..., None] * 18
        h -= c * .18
    elif name == "grass":
        base = np.array([65, 77, 50], dtype=np.float32)
        shade = (n - .5) * 62 + (fine - .5) * 28
        rgb[:] = base + shade[..., None]
        rgb[..., 0] += (noise(35) - .5) * 20
        rgb[..., 1] += (noise(65) - .5) * 22
        # Sparse blades, not a flat saturated green plane.
        blades = Image.new("L", (SIZE, SIZE), 0)
        d = ImageDraw.Draw(blades)
        for _ in range(1900):
            x, y = int(RNG.integers(0, SIZE)), int(RNG.integers(0, SIZE))
            d.line((x, y, x + int(RNG.integers(-3, 4)), y - int(RNG.integers(2, 9))), fill=55, width=1)
        b = np.asarray(blades, dtype=np.float32) / 255
        rgb[..., 1] += b * 20
        h += b * .12
    elif name == "path":
        base = np.array([112, 108, 99], dtype=np.float32)
        shade = (n - .5) * 40 + (fine - .5) * 18
        rgb[:] = base + shade[..., None]
        stains = gaussian_filter(noise(65), 3) - .5
        rgb += stains[..., None] * 25
        h += stains * .15
    elif name == "wall":
        base = np.array([132, 120, 103], dtype=np.float32)
        shade = (n - .5) * 28 + (fine - .5) * 14
        rgb[:] = base + shade[..., None]
        pores = noise(420)
        rgb += (pores - .5)[..., None] * 16
        h += (pores - .5) * .08
    elif name == "wood":
        yy = np.arange(SIZE, dtype=np.float32)[:, None]
        plank = np.sin(yy / 34.0 * np.pi) * .5 + .5
        grain = noise(260)
        shade = (n - .5) * 22 + (grain - .5) * 16 - plank * 16
        base = np.array([83, 52, 33], dtype=np.float32)
        rgb[:] = base + shade[..., None]
        h += (plank - .5) * .17 + (grain - .5) * .09
        # Nail heads and darker board joints.
        for y in range(34, SIZE, 68):
            for x in (95, 360, 625):
                yy0 = min(SIZE - 1, y + int(RNG.integers(-6, 7)))
                xx0 = min(SIZE - 1, x + int(RNG.integers(-10, 11)))
                rgb[max(0, yy0-2):yy0+3, max(0, xx0-2):xx0+3] -= 22
    elif name == "roof":
        base = np.array([65, 43, 39], dtype=np.float32)
        shade = (n - .5) * 25 + (fine - .5) * 14
        rgb[:] = base + shade[..., None]
        yy, xx = np.indices((SIZE, SIZE))
        row = (yy // 48)
        shift = (row % 2) * 36
        seam = ((yy % 48) < 3) | (((xx + shift) % 72) < 3)
        rgb[seam] *= .48
        h[seam] -= .15
        rgb[..., 0] += (n - .5) * 8
    else:
        raise ValueError(name)

    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    h = np.clip(h, 0, 1)
    return rgb, h


def save_maps(name: str):
    rgb, h = make_height(name)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgb, "RGB").save(OUT / f"{name}_diff.jpg", quality=91, optimize=True)
    # Height-gradient tangent-space normal map.
    gy, gx = np.gradient(h.astype(np.float32))
    strength = 5.0 if name in ("asphalt", "path", "wall") else 3.6
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(nx)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack(((nx / norm + 1) * 127.5, (ny / norm + 1) * 127.5, (nz / norm + 1) * 127.5), axis=-1)
    Image.fromarray(np.clip(normal, 0, 255).astype(np.uint8), "RGB").save(OUT / f"{name}_nor.jpg", quality=94, optimize=True)
    # Roughness is deliberately high for worn outdoor surfaces.
    rough = np.clip(0.72 + (noise(70) - .5) * .22 + (h - .5) * .10, .42, .98)
    Image.fromarray((rough * 255).astype(np.uint8), "L").save(OUT / f"{name}_rough.jpg", quality=92, optimize=True)
    print(name, "saved")


if __name__ == "__main__":
    for material in ("asphalt", "grass", "path", "wall", "wood", "roof"):
        save_maps(material)
