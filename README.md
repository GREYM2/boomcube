# Boomcube

A small 2D shooter made in Godot 4.7. You are a cube with a shotgun and no legs: recoil is the only way to move.

## Run

Open `project.godot` in Godot 4.7 and press F5.

## Controls

| Input | Action |
|---|---|
| Mouse | Aim |
| Left click | Shoot, which throws you the opposite way |
| R | Restart the level |
| Esc | Pause |

## Test

Checks that every level can be finished, then lets a bot play it:

```
godot --headless --fixed-fps 120 --path . res://tests/test.tscn
```

Add `-- level=2` to test one level.
