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
## Decorative torch lights.
var torches: Array[Vector2] = []
