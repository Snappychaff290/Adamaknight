class_name LevelGeometry
extends Node2D
## Builds solid StaticBody2D rectangles on the `world` layer and draws them with the level
## art (TileArt: hand-drawn tiles + procedural fills), one MATERIAL per solid. Materials
## also decide surface effects (e.g. which surfaces spark when slid on: material_at()).

const TILE_ART := preload("res://levels/tile_art.gd")
const BACKDROP := preload("res://levels/backdrop.gd")
const FOLIAGE := preload("res://levels/foliage.gd")

@export var solids: Array[Rect2] = []
## Optional material per solid (same index); empty / "" = picked automatically:
## solids starting at the ceiling and tall narrow pillars are stone, the rest grass.
@export var materials: PackedStringArray = []
@export var fill_color: Color = Color(0.3, 0.28, 0.36)
@export var edge_color: Color = Color(0.55, 0.5, 0.62)
@export var speck_color: Color = Color(0.22, 0.2, 0.27)


func _ready() -> void:
	add_to_group(&"level_geometry")
	for r: Rect2 in solids:
		var body := StaticBody2D.new()
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var cs := CollisionShape2D.new()
		cs.shape = shape
		cs.position = r.get_center()
		body.add_child(cs)
		add_child(body)
	if TILE_ART.has_art() and not solids.is_empty():
		for i: int in solids.size():
			var material_name: String = material_of(i)
			BACKDROP.add_chunks(self, TILE_ART.texture_for(material_name, solids, i), solids[i].position)
			if material_name == "grass":
				FOLIAGE.add_to(self, solids, i)
	queue_redraw()


## Material of solid `i`.
func material_of(i: int) -> String:
	if i < materials.size() and materials[i] != "":
		return materials[i]
	var r: Rect2 = solids[i]
	if r.position.y <= 0.0 or (r.size.y > r.size.x * 3.0 and r.size.y > 40.0):
		return "stone"
	return "grass"


## Material of the solid at `pos` ("" if none). Probe just inside a surface, e.g. one
## pixel below the feet for the floor.
func material_at(pos: Vector2) -> String:
	for i: int in solids.size():
		if solids[i].grow(0.5).has_point(pos):
			return material_of(i)
	return ""


func _draw() -> void:
	if TILE_ART.has_art():
		return  # drawn by the sprites made in _ready
	# No tile art yet: placeholder blocks.
	for r: Rect2 in solids:
		draw_rect(r, fill_color)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), edge_color)
		for y: int in range(int(r.position.y) + 2, int(r.end.y), 3):
			for x: int in range(int(r.position.x), int(r.end.x), 2):
				if ((x * 73856093) ^ (y * 19349663)) & 15 == 0:
					draw_rect(Rect2(x, y, 1, 1), speck_color)
