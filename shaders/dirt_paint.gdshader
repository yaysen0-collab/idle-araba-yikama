// Dirt layer for washing by hand: the dirt (wheel mud included) disappears where the water has
// touched. clean_mask is painted on the CPU at every hose contact (white = washed), same size as the layer.
// fade takes away whatever is left at the very end of the rinse.
shader_type canvas_item;

uniform sampler2D clean_mask : filter_linear;
uniform float fade = 1.0;

// dirt colour/strength set by the car (white = the drawing as it is)
uniform vec4 tint = vec4(1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.a *= (1.0 - texture(clean_mask, UV).r) * fade;
	COLOR = c * tint;
}
