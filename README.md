# WW2 Campaign Demo

A level-based, story-driven WW2 first-person shooter, built with **Godot 4.8**.
This repository is the demo: one playable mission, to be extended later.

## Plan
1. **Foundations** – Godot project, free CC0 assets, Windows export. *(done)*
2. **Core shooting prototype** – movement, rifle and SMG, enemy soldiers, health/ammo.
3. **Demo mission** – a short story level (a squad pushing through a French village, 1944).
4. **Polish and package** – menu, sound, effects, settings, downloadable Windows build.

## Controls (current)
WASD move · Mouse look · Shift sprint · Ctrl/C crouch · Space jump · Esc frees the mouse (click to recapture)

## Working on it
- Open the folder in Godot 4.8 (`project.godot`).
- `python3 tools/fetch_polyhaven.py` re-downloads the CC0 Poly Haven assets.
- `godot -s res://tools/screenshot.gd -- <scene> <out.png> [frames]` saves a screenshot.
- Windows build: `godot --headless --export-release "Windows Desktop" build/windows/WW2CampaignDemo.exe`

## Credits
All third-party assets are CC0; see `assets/polyhaven/CREDITS.md`.
