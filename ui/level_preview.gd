class_name LevelPreview
extends Control
## Draws a miniature of a level (solids, spawn points, pickup points), scaled to fit this
## control. Used as the level-select thumbnail and as the dimmed menu backdrop.

var level: LevelDef
var solid_color: Color = Color(0.45, 0.42, 0.56)
var back_color: Color = Color(0.07, 0.06, 0.1)
## Show spawn / pickup markers (off for the backdrop).
var show_markers: bool = true


func set_level(new_level: LevelDef) -> void:
	level = new_level
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), back_color)
	if level == null:
		return
	# Fit the whole level, keeping its aspect ratio (wide levels get a letterbox).
	var k: float = minf(size.x / level.size.x, size.y / level.size.y)
	var s := Vector2(k, k)
	draw_set_transform((size - level.size * k) * 0.5)
	for r: Rect2 in level.solids:
		draw_rect(Rect2(r.position * s, (r.size * s).max(Vector2.ONE)), solid_color)
	if not show_markers:
		return
	for i: int in level.pickup_points.size():
		draw_circle(level.pickup_points[i] * s, 2.0, Color(0.6, 1.0, 0.6, 0.9))
	for i: int in mini(level.spawn_points.size(), 2):
		draw_rect(Rect2(level.spawn_points[i] * s - Vector2(2, 3), Vector2(4, 6)), Palette.player_color(i))
