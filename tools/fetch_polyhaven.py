#!/usr/bin/env python3
"""Download the CC0 Poly Haven assets this project uses.

Run from the repository root:  python3 tools/fetch_polyhaven.py
Assets land in assets/polyhaven/{textures,models,hdris}/<id>/ and are listed
in assets/polyhaven/CREDITS.md. Everything on Poly Haven is CC0.
"""
import json
import pathlib
import urllib.request

API = "https://api.polyhaven.com"
RES = "1k"
# Poly Haven asks API clients to send a User-Agent naming the project.
HEADERS = {"User-Agent": "ww2-campaign-demo-asset-fetch/1.0"}
ROOT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "polyhaven"

TEXTURES = [
    "cobblestone_floor_08",   # village street
    "brown_mud",              # fields / roadside
    "plastered_wall_03",      # house walls
    "old_stone_wall",         # garden walls
    "clay_roof_tiles",        # roofs
    "weathered_brown_planks", # doors, barricades
    "sparse_grass",           # meadows around the village
    "plaster_stone_wall_01",  # house walls (variant)
    "worn_mossy_plasterwall", # house walls (variant)
    "rough_plaster_broken",   # damaged house walls
    "red_slate_roof_tiles_01",# roofs (variant)
    "wood_shutter",           # window shutters
    "burned_ground_01",       # shell craters, burnt floors
    "hessian_230",            # sandbag cloth
]
MODELS = [
    "bolt_action_rifle_7_62",
    "wooden_military_crate",
    "old_military_crate",
    "ammo_box",
    "wooden_barrels_01",
    "wooden_crate_01",
    # village dressing
    # (Poly Haven's living trees are 0.1-1 GB scans, too heavy for a game; trees
    # will come from Sketchfab game-ready models instead.)
    "dead_tree_trunk",
    "shrub_02", "shrub_04", "grass_medium_01", "rock_moss_set_01",
    "street_lamp_01", "wine_barrel_01", "wooden_ladder", "old_tyre",
    "rusted_wheel_rim_01", "covered_car", "wooden_picnic_table", "hand_truck",
    # military props
    "cement_bag", "metal_jerrycan_green", "old_gas_mask", "stick_grenade",
    "vintage_radio_transceiver", "binoculars", "service_pistol",
]
HDRIS = ["kloofendal_overcast_puresky", "farmland_overcast"]


def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS)) as r:
        return json.load(r)


def download(url, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists():
        return
    with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS)) as r, open(dest, "wb") as f:
        f.write(r.read())


def author_line(asset_id):
    info = get_json(f"{API}/info/{asset_id}")
    authors = ", ".join(info.get("authors", {}).keys())
    return f"- {info['name']} (`{asset_id}`) by {authors}: https://polyhaven.com/a/{asset_id}"


def main():
    credits = ["# Poly Haven assets (CC0)", ""]
    for tid in TEXTURES:
        files = get_json(f"{API}/files/{tid}")
        for key, suffix in (("Diffuse", "diff"), ("nor_gl", "nor_gl"), ("arm", "arm")):
            url = files[key][RES]["jpg"]["url"]
            download(url, ROOT / "textures" / tid / f"{tid}_{suffix}_{RES}.jpg")
        credits.append(author_line(tid))
    for mid in MODELS:
        g = get_json(f"{API}/files/{mid}")["gltf"][RES]["gltf"]
        base = ROOT / "models" / mid
        download(g["url"], base / pathlib.Path(g["url"]).name)
        for rel, item in g.get("include", {}).items():
            download(item["url"], base / rel)
        credits.append(author_line(mid))
    for hid in HDRIS:
        url = get_json(f"{API}/files/{hid}")["hdri"]["2k"]["hdr"]["url"]
        download(url, ROOT / "hdris" / f"{hid}_2k.hdr")
        credits.append(author_line(hid))
    (ROOT / "CREDITS.md").write_text("\n".join(credits) + "\n")
    print("done")


if __name__ == "__main__":
    main()
