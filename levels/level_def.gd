class_name LevelDef
extends RefCounted
## Plain description of one level: geometry and points of interest. Built in code by
## LevelLibrary.

var display_name: String = "Level"
## Level bounds in pixels. Bigger than one screen (640x360) = the camera follows the
## players and zooms out to keep both in view.
var size: Vector2 = Vector2(640, 360)
var description: String = ""
## Solid rectangles (floor, walls, platforms).
var solids: Array[Rect2] = []
## Player spawn points (player centers). The first two are the starting spots.
var spawn_points: Array[Vector2] = []
## Where weapon pickups appear.
var pickup_points: Array[Vector2] = []
## Backdrop look: "keep", "hall", "cellar", "sunset" or "night" (levels/level_theme.gd).
var theme: String = "keep"
## Decorative torch lights.
var torches: Array[Vector2] = []
## Turrets (REFLECT mode / training). Empty = REFLECT mode uses default ceiling turrets.
var turret_points: Array[Vector2] = []
## TurretManager.Kind per turret point.
var turret_kinds: Array[int] = []


## Turret layout for REFLECT mode: the level's own, else two shooters in the top corners
## and a lobber in the middle of the ceiling.
func reflect_turrets() -> Array:
	if not turret_points.is_empty():
		return [turret_points, turret_kinds]
	var points: Array[Vector2] = [Vector2(40, 26), Vector2(size.x - 40, 26), Vector2(size.x * 0.5, 26)]
	var kinds: Array[int] = [TurretManager.Kind.SHOOTER, TurretManager.Kind.SHOOTER, TurretManager.Kind.LOBBER]
	return [points, kinds]
