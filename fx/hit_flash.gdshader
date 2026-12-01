shader_type canvas_item;
// White hit-flash for sprites. Drive `flash` 1 -> 0 from FX code.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(tex.rgb, flash_color.rgb, flash), tex.a);
}
