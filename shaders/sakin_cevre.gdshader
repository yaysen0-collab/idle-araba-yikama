// The street around the wash (background only): a bit less colour and slightly lighter, so the cars, the
// water and the worker stand out. Applied to the background sprite, never to the whole screen.
shader_type canvas_item;

uniform float doygunluk = 1.0;
uniform float acik = 0.13;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 r = mix(vec3(l), c.rgb, doygunluk);
	r = mix(r, vec3(1.0), acik);
	COLOR = vec4(r, c.a);
}
