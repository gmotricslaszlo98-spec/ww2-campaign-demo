# WW2 Campaign Demo

A level-based, story-driven WW2 first-person shooter, built with **Godot 4.8**.
This repository is the demo: one playable mission, to be extended later.

## Plan
1. **Foundations** – Godot project, free CC0 assets, Windows export. *(done)*
2. **Core shooting prototype** – movement, rifle and SMG, enemy soldiers, health/ammo.
3. **Demo mission** – a short story level (a squad pushing through a French village, 1944).
4. **Polish and package** – menu, sound, effects, settings, downloadable Windows build.

## Controls (current)
WASD move · Mouse look · Shift sprint · Ctrl/C crouch · Space jump · 1-4 or mouse wheel switch weapon · R reload animation · F1 credits · Esc frees the mouse (click to recapture)

## Working on it
- Open the folder in Godot 4.8 (`project.godot`).
- `python3 tools/fetch_polyhaven.py` re-downloads the CC0 Poly Haven assets.
- `python3 tools/fetch_sketchfab.py` re-downloads the Sketchfab models listed in `tools/sketchfab_models.json` (needs a Sketchfab API token; only CC0/CC-BY accepted).
- `godot -s res://tools/screenshot.gd -- <scene> <out.png> [frames]` saves a screenshot.
- Windows build: `godot --headless --export-release "Windows Desktop" build/windows/WW2CampaignDemo.exe`

## Credits
Poly Haven assets are CC0 (`assets/polyhaven/CREDITS.md`). Sketchfab models are CC-BY 4.0 (`assets/sketchfab/CREDITS.md`); their authors are credited in-game on the F1 credits screen, which the licence requires.

## Hands on the weapons
The first-person arms come from an animated rig (`scripts/player/view_model.gd`). A skeleton modifier (`hand_contact_modifier.gd`) keeps palms and fingers on each weapon's surface every frame, using a solid 5 mm grid of the weapon in `assets/volumes/`. After changing a weapon model or its fit in `weapon_holder.gd`, re-bake:

    godot --headless -s res://tools/dump_weapon_triangles.gd
    python3 tools/bake_weapon_volumes.py
