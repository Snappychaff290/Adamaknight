shader_type canvas_item;
// Darkens the screen corners so the eye stays on the fight.

uniform vec4 tint : source_color = vec4(0.02, 0.01, 0.05, 1.0);
uniform float strength = 0.38;

void fragment() {
	float d = length((UV - 0.5) * 2.0);
	COLOR = vec4(tint.rgb, smoothstep(0.65, 1.45, d) * strength);
}
