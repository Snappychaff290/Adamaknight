class_name PixelView
extends SubViewportContainer
## Renders the game world on a fixed art-pixel grid at any camera zoom.
##
## The world (level, players, projectiles, FX, camera) lives inside `viewport`, where one
## viewport pixel is always one art pixel. The camera never zooms inside it; instead, to
## "zoom out" the viewport is made BIGGER (it shows more of the level) and this container
## is scaled down to still fill the 640x360 layout. Because the project uses stretch mode
## "canvas_items", that result is drawn at the screen's full resolution with nearest
## filtering: everything (sprites, lines, particles) stays chunky pixel art and as crisp as
## the screen allows, at every zoom level. Input (e.g. mouse aim) is forwarded into the
## viewport by SubViewportContainer.

const BASE: Vector2 = Vector2(640, 360)

var viewport: SubViewport
## Camera inside the viewport; its view_zoom() drives the viewport size.
var camera: ShakeCamera


func _init() -> void:
	stretch = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(BASE)
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	size = BASE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(_delta: float) -> void:
	var z: float = camera.view_zoom() if camera != null else 1.0
	# Resize in 8 px steps: reallocating the render target every frame while the camera
	# eases its zoom causes hitches.
	var w: int = maxi(snappedi(roundi(BASE.x / z), 8), 8)
	var h: int = maxi(roundi(w * BASE.y / BASE.x), 1)
	if viewport.size != Vector2i(w, h):
		viewport.size = Vector2i(w, h)
		size = Vector2(w, h)
	scale = Vector2(BASE.x / float(w), BASE.y / float(h))


## Converts a position in the viewport's canvas (e.g. get_global_transform_with_canvas)
## to the 640x360 layout used by the HUD.
func to_layout(viewport_pos: Vector2) -> Vector2:
	return position + viewport_pos * scale
