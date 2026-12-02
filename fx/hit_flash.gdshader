shader_type canvas_item;
// Sprite shader for players: white hit-flash (drive `flash` 1 -> 0 from FX code), an
// optional 1 px outline in `outline_color` (alpha 0 = no outline) around the art.
// (Armor colors are baked into the textures on load: Player.tinted.)

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform vec4 outline_color : source_color = vec4(0.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	if (tex.a < 0.01 && outline_color.a > 0.0) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float around = texture(TEXTURE, UV + vec2(px.x, 0.0)).a + texture(TEXTURE, UV - vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV + vec2(0.0, px.y)).a + texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		if (around > 0.0) {
			tex = outline_color;
		}
	}
	COLOR = vec4(mix(tex.rgb, flash_color.rgb, flash), tex.a);
}
