// Car paint only (the clean body layer): a touch more colour and a slight lift so the paint reads fresh and
// light, not deep. Not a screen filter: the background, people and HUD keep their drawings as they are.
shader_type canvas_item;

uniform float doygunluk = 1.0;
uniform float kontrast = 1.0;
uniform float acik = 0.16;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 r = mix(vec3(l), c.rgb, doygunluk);
	r = (r - 0.5) * kontrast + 0.5;
	r = mix(r, vec3(1.0), acik);
	COLOR = vec4(clamp(r, 0.0, 1.0), c.a);
}
