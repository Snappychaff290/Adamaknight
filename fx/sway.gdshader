shader_type canvas_item;
// Pixel-perfect swaying for hanging / growing things (grass, roots, banners, chains).
// Whole texture pixels are shifted sideways, more the further they are from the anchored
// edge, so the art stays on the pixel grid. Lit like any other sprite.

// 1 = anchored at the bottom (grass), 0 = anchored at the top (roots, banners).
uniform float anchor_bottom = 0.0;
// Largest shift in pixels at the free end, and how fast it swings.
uniform float amount = 1.4;
uniform float speed = 1.3;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 cell = floor(UV * size);
	float free_end = (cell.y + 0.5) / size.y;
	if (anchor_bottom > 0.5) {
		free_end = 1.0 - free_end;
	}
	// Two waves travelling across the level read as gusts of wind.
	float wind = sin(TIME * speed - world_pos.x * 0.035) * 0.65
			+ sin(TIME * speed * 2.3 - world_pos.x * 0.011) * 0.35;
	float from_x = cell.x - floor(wind * free_end * amount + 0.5);
	vec4 tex = texture(TEXTURE, (vec2(from_x, cell.y) + 0.5) * TEXTURE_PIXEL_SIZE);
	if (from_x < 0.0 || from_x >= size.x) {
		tex.a = 0.0;
	}
	COLOR = tex;
}
