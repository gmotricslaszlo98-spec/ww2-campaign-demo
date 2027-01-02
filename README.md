# WW2 Campaign Demo

A level-based, story-driven WW2 first-person shooter, built with **Godot 4.8**.
This repository is the demo: one playable mission, to be extended later.

## Plan
1. **Foundations** – Godot project, free CC0 assets, Windows export. *(done)*
2. **Core shooting prototype** – aiming, firing, reloading, recoil, ammo, targets. *(done; enemies that fight back come next)*
3. **Demo mission** – a short story level (a squad pushing through a French village, 1944).
4. **Polish and package** – menu, sound, effects, settings, downloadable Windows build.

## Controls (current)
WASD move · Mouse look · Left mouse fire · Right mouse aim (hold Shift to steady) · R reload · 1-4 or mouse wheel switch weapon · Shift sprint · Ctrl/C crouch · Space jump · F1 credits · Esc frees the mouse (click to recapture)

## Working on it
- Open the folder in Godot 4.8 (`project.godot`).
- `python3 tools/fetch_polyhaven.py` re-downloads the CC0 Poly Haven assets.
- `python3 tools/fetch_sketchfab.py` re-downloads the Sketchfab models listed in `tools/sketchfab_models.json` (needs a Sketchfab API token; only CC0/CC-BY accepted).
- `godot -s res://tools/screenshot.gd -- <scene> <out.png> [frames]` saves a screenshot.
- `python3 tools/make_sounds.py` re-makes the mechanism and impact sounds; `tools/cut_gun_sounds.py` cuts the gunshots from a CC0 recording library.
- `godot --headless --fixed-fps 60 -s res://tools/test_shooting.gd` checks the shooting rules.
- Windows build: `godot --headless --export-release "Windows Desktop" build/windows/WW2CampaignDemo.exe`

## Credits
Poly Haven assets are CC0 (`assets/polyhaven/CREDITS.md`). Sketchfab models are CC-BY 4.0 (`assets/sketchfab/CREDITS.md`); their authors are credited in-game on the F1 credits screen, which the licence requires.

## Weapons
- `scripts/weapons/weapon_stats.gd`: all numbers per gun (rate of fire, damage, recoil, sights, where the hands go).
- `scripts/player/weapon_holder.gd`: firing, aiming, switching, sway and recoil. `scripts/weapons/weapon_effects.gd`: flash, impacts, cases, sound.
- `scripts/targets/`: soldiers and practice boards.

## Hands on the weapons
The first-person arms come from two animated rigs, one for rifles and one for submachine guns (`scripts/player/view_model.gd`). Reloads are our own: `clip_reload.gd` (rifles, also working the bolt after a shot) and `magazine_reload.gd` (submachine guns, with the MP 40's cocking handle when it ran empty) lead one hand along a smooth path (`hand_path.gd`), and `led_hand.gd` fits its fingers to what it holds. Each gun is mounted with its trigger at the animator's trigger finger, `weapon_hold_modifier.gd` places both hands from the gun's `hold` entry in the stats, and `hand_contact_modifier.gd` opens the fingers so they rest on the surface, using a solid 5 mm grid of the weapon in `assets/volumes/`. After changing a weapon model, re-bake:

    godot --headless -s res://tools/dump_weapon_triangles.gd
    python3 tools/bake_weapon_volumes.py
