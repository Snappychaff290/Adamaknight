shader_type canvas_item;
// Drifting ground fog: scrolling value noise in a few flat steps, dithered, on the art
// pixel grid. Lit by the scene, so torches and shots glow in it.

uniform vec4 fog_color : source_color = vec4(0.6, 0.6, 0.8, 0.2);
uniform vec2 size_px = vec2(640.0, 60.0);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 cell = floor(UV * size_px);
	float n = value_noise(cell * vec2(0.013, 0.05) + vec2(TIME * 0.10, 0.0)) * 0.6
			+ value_noise(cell * vec2(0.035, 0.09) + vec2(40.0 - TIME * 0.16, TIME * 0.04)) * 0.4;
	float depth = cell.y / size_px.y;  // 0 at the top edge, 1 at the ground
	float density = clamp(depth * 1.5 - (1.0 - n) * 0.9, 0.0, 1.0);
	float checker = mod(cell.x + cell.y, 2.0) * 0.5;
	density = floor(density * 5.0 + checker) / 5.0;
	COLOR = vec4(fog_color.rgb, fog_color.a * density);
}
