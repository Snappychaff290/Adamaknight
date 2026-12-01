class_name LevelGeometry
extends Node2D
## Builds solid StaticBody2D rectangles on the `world` layer and draws them as
## placeholder pixel-art blocks.

@export var solids: Array[Rect2] = []
@export var fill_color: Color = Color(0.3, 0.28, 0.36)
@export var edge_color: Color = Color(0.55, 0.5, 0.62)
@export var speck_color: Color = Color(0.22, 0.2, 0.27)


func _ready() -> void:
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
	queue_redraw()


func _draw() -> void:
	for r: Rect2 in solids:
		draw_rect(r, fill_color)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), edge_color)
		# Deterministic speckle so blocks read as stone rather than flat fills.
		for y: int in range(int(r.position.y) + 2, int(r.end.y), 3):
			for x: int in range(int(r.position.x), int(r.end.x), 2):
				if ((x * 73856093) ^ (y * 19349663)) & 15 == 0:
					draw_rect(Rect2(x, y, 1, 1), speck_color)
