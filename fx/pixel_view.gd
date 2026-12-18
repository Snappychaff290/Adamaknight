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


## "Sharp bilinear" upscaling: every art pixel stays a crisp block, but its edges are
## blended over one screen pixel, so non-whole zoom factors and sub-pixel scrolling don't
## make pixel edges snap back and forth (shimmer) from frame to frame.
const SMOOTH_PIXELS_SHADER: String = """
shader_type canvas_item;
void fragment() {
	vec2 tex_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 px = UV * tex_size;
	vec2 cell = floor(px + 0.5);
	vec2 frac_part = px - cell;
	vec2 texels_per_screen_px = max(fwidth(px), vec2(1e-4));
	frac_part = clamp(frac_part / texels_per_screen_px, -0.5, 0.5);
	COLOR = texture(TEXTURE, (cell + frac_part) / tex_size);
}
"""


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
	# Linear filtering + the sharp-bilinear shader (see above).
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shader := Shader.new()
	shader.code = SMOOTH_PIXELS_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	material = mat


## The render target only grows/shrinks in steps of this many pixels (reallocating it
## every frame while the camera eases its zoom causes hitches).
const RESIZE_STEP: int = 32


func _process(_delta: float) -> void:
	var z: float = camera.view_zoom() if camera != null else 1.0
	# How many art pixels wide the visible area is (continuous, so zooming is smooth).
	var visible_w: float = BASE.x / maxf(z, 0.01)
	# The viewport is at least that big, rounded UP to a step (with some slack before it
	# shrinks again), so resizing it is rare.
	var w: int = viewport.size.x
	if w < ceili(visible_w) or w > ceili(visible_w) + RESIZE_STEP * 2:
		w = maxi(ceili(visible_w / RESIZE_STEP) * RESIZE_STEP, RESIZE_STEP)
		var h: int = maxi(roundi(w * BASE.y / BASE.x), 1)
		viewport.size = Vector2i(w, h)
		size = Vector2(w, h)
	# Scale is continuous: exactly visible_w art pixels fill the 640 px layout. The extra
	# border of the (bigger) viewport hangs off-screen, centered, so the camera center
	# stays in the middle of the screen. Changing scale smoothly instead of in steps is
	# what keeps zooming from jittering.
	var s: float = BASE.x / visible_w
	scale = Vector2(s, s)
	# Centered, then shifted by the camera's sub-pixel fraction (smooth scrolling while the
	# camera itself stays on whole art pixels).
	var sub: Vector2 = camera.subpixel() if camera != null else Vector2.ZERO
	position = (BASE - Vector2(viewport.size) * s) * 0.5 - sub * s


## Converts a position in the viewport's canvas (e.g. get_global_transform_with_canvas)
## to the 640x360 layout used by the HUD.
func to_layout(viewport_pos: Vector2) -> Vector2:
	return position + viewport_pos * scale
