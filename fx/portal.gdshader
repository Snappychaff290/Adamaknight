shader_type canvas_item;
render_mode unshaded;
// Door portal: draws ONLY the door art's #00ff00 pixels, as a pixelated spinning spiral in
// `portal_color` with a bright core. The rest of the door is drawn by a normal sprite.

uniform vec4 portal_color : source_color = vec4(0.4, 0.8, 1.0, 1.0);
// Center of the green area, in texture pixels, and the texture size in pixels.
uniform vec2 center_px = vec2(8.0, 8.0);
uniform vec2 size_px = vec2(16.0, 16.0);
uniform float spin_speed = 3.0;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	bool portal = t.a > 0.5 && t.r < 0.05 && t.g > 0.95 && t.b < 0.05;
	if (!portal) {
		COLOR = vec4(0.0);
	} else {
		// Work per texture pixel so the spiral stays chunky pixel art.
		vec2 d = floor(UV * size_px) + 0.5 - center_px;
		float r = length(d);
		float a = atan(d.y, d.x);
		float arms = sin(a * 3.0 + r * 0.8 - TIME * spin_speed);
		float band = step(0.0, arms);
		vec3 dark = portal_color.rgb * 0.22;
		vec3 lite = mix(portal_color.rgb, vec3(1.0), 0.3);
		vec3 col = mix(dark, lite, band);
		float core = clamp(1.0 - r / 5.0, 0.0, 1.0);
		col = mix(col, vec3(1.0), core * 0.85);
		COLOR = vec4(col, 1.0);
	}
}
