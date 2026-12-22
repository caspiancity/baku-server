#!/usr/bin/env python3
"""Fetch pinned, mobile-friendly PBR/GLB assets from permissively licensed sources.
Downloads are optional: the project includes procedural texture fallbacks and
procedural character/vehicle meshes so offline builds still work.
"""
from __future__ import annotations
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DL = ROOT / "assets" / "dl"
ASSETS = ROOT / "assets"
UA = "Bodycam-10-31/1.0 (Godot 4.3 asset bootstrap)"


def fetch(url: str, timeout: int = 40) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as response:
        if response.status != 200:
            raise RuntimeError(f"HTTP {response.status}: {url}")
        return response.read()


def save_url(url: str, path: Path, min_size: int = 32) -> bool:
    if path.exists() and path.stat().st_size >= min_size:
        print(f"[cached] {path.relative_to(ROOT)}")
        return True
    for attempt in range(3):
        try:
            data = fetch(url)
            if len(data) < min_size:
                raise ValueError(f"short download ({len(data)} bytes)")
            if path.suffix.lower() == ".glb" and data[:4] != b"glTF":
                raise ValueError("download is not a GLB file")
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(path.suffix + ".part")
            tmp.write_bytes(data)
            tmp.replace(path)
            print(f"[ok] {path.relative_to(ROOT)} ({len(data):,} bytes)")
            return True
        except Exception as exc:
            print(f"[retry {attempt + 1}/3] {path.name}: {exc}")
            time.sleep(1.5 * (attempt + 1))
    print(f"[fallback] {path.name} will use procedural geometry")
    return False


def polyhaven_texture(asset_id: str, kind: str, filename: str) -> None:
    try:
        data = json.loads(fetch(f"https://api.polyhaven.com/files/{asset_id}"))
        item = data[kind]["1k"]["jpg"]["url"]
        save_url(item, DL / filename, min_size=500)
    except Exception as exc:
        print(f"[fallback] Poly Haven {asset_id}/{kind}: {exc}")


def main() -> int:
    DL.mkdir(parents=True, exist_ok=True)

    # Poly Haven assets are CC0. Generated maps under assets/generated are kept
    # in git and remain available if a CI runner cannot reach the API.
    try:
        sky = json.loads(fetch("https://api.polyhaven.com/files/venice_sunset"))
        save_url(sky["hdri"]["1k"]["hdr"]["url"], DL / "sky.hdr", min_size=20_000)
    except Exception as exc:
        print(f"[fallback] HDRI: {exc}")

    textures = {
        "asphalt": "asphalt_02",
        "grass": "forrest_ground_01",
        "path": "cobblestone_floor_08",
        "wall": "weathered_brown_planks",
        "wood": "wood_table_001",
        "roof": "roof_09",
    }
    for material, asset_id in textures.items():
        for key, suffix in (("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")):
            polyhaven_texture(asset_id, key, f"{material}_{suffix}.jpg")

    # Pinned versions keep builds reproducible. Models are chosen for mobile
    # triangle budgets and permissive licenses; see THIRD_PARTY_NOTICES.md.
    models = {
        "police_car.glb": ("https://tevy.dev/models/police-car/v1/lod2.glb", 20_000),
        "pistol.glb": ("https://tevy.dev/models/service-pistol/v1/lod1.glb", 20_000),
        # These characters ship with skinned meshes AND embedded Idle/Walk/Run clips.
        # Their 17-bone rigs and real cloth/skin textures are a better mobile tradeoff
        # than static renders or animation-ready models with no clips in the GLB.
        "officer.glb": ("https://models.vinish.dev/people/soldier.glb", 80_000),
        "suspect.glb": ("https://models.vinish.dev/people/casual-man.glb", 80_000),
        "suspect_alt.glb": ("https://models.vinish.dev/people/business-man.glb", 80_000),
    }
    for filename, (url, min_size) in models.items():
        save_url(url, ASSETS / filename, min_size=min_size)

    # Don't fail the project if one remote asset is temporarily unavailable.
    generated = ASSETS / "generated"
    required = [generated / f"{n}_diff.jpg" for n in ("asphalt", "grass", "path", "wall", "wood", "roof")]
    missing = [p for p in required if not p.exists()]
    if missing:
        print("Missing committed fallback maps:", ", ".join(str(x) for x in missing))
        return 1
    print("Asset bootstrap complete; unavailable models will use local fallbacks.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
