class_name FxResources
extends RefCounted
## Shared, lazily-built visual resources (light gradient, unshaded material, pixel texture).

static var _light_texture: GradientTexture2D
static var _unshaded: CanvasItemMaterial
static var _pixel: ImageTexture


## Soft radial falloff used by every PointLight2D (128 px across at texture_scale 1).
static func light_texture() -> GradientTexture2D:
	if _light_texture == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.45))
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = g
		_light_texture.width = 128
		_light_texture.height = 128
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	return _light_texture


## Ignores CanvasModulate/lights so emissive things (projectiles, sparks) glow in the dark.
static func unshaded_material() -> CanvasItemMaterial:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _unshaded


## 1x1 white texture for pixel particles.
static func pixel_texture() -> ImageTexture:
	if _pixel == null:
		var img := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_pixel = ImageTexture.create_from_image(img)
	return _pixel
