// The concept shadow was cut at the concept frame's left edge (x = 0); fade that edge
// out so the cut never shows once the car sits in the wider street.
shader_type canvas_item;

uniform float fade_px = 70.0;
uniform float width_px = 1012.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.a *= smoothstep(0.0, fade_px, UV.x * width_px);
	COLOR = c;
}
