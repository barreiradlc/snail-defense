# Snail Defense — Minimal Godot Isometric Prototype

Quick prototype for a 3D isometric tower-defense in Godot (prototype assets).

How to open
- Open Godot (recommended Godot 4.x) and `Import` or `Open` the folder: `c:/Users/User/Documents/snail-defense`.
- Open the `Main.tscn` scene to run.

Controls
- Left click: place a Salt Gun (short-range damage)
- Right click: place a Trap (one-shot high damage when enemy walks over)
- Middle click (or mouse wheel click): place an Eye (hovers above an enemy and "cries" damage over time)

Notes
- This is a small prototype: tiles, enemies and towers are primitive meshes and scripts are in `scripts/`.
- Main scene: `Main.tscn`
- Scenes are in `scenes/` and scripts in `scripts/`.

Next steps you might want:
- Add proper 3D models and sounds
- Replace simple distance checks with physics Areas for collisions
- Add UI for money, waves, and tower upgrades
