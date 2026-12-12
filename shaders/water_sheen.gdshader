// Moving sheet of water, drawn on the wash mask texture so it never leaves the car's
// washable surfaces. A bright band at the front plus a fading wet sheen behind it.
shader_type canvas_item;

uniform vec2 tex_size = vec2(1012.0, 720.0);
uniform vec2 origin_px = vec2(302.0, 715.0);
uniform vec2 axis_px = vec2(173.94, -81.23);
uniform float t_min = 0.0;
uniform float t_max = 1.0;
uniform float water_t = -1.0;
uniform float band = 0.075;
uniform vec4 water_color : source_color = vec4(0.84, 0.94, 1.0, 1.0);
uniform float strength = 1.0;

void fragment() {
	vec4 m = texture(TEXTURE, UV);
	vec2 p = UV * tex_size;
	float t = (dot(p - origin_px, axis_px) / dot(axis_px, axis_px) - t_min) / (t_max - t_min);
	float front = smoothstep(water_t - band, water_t - 0.01, t) * (1.0 - smoothstep(water_t - 0.01, water_t + 0.01, t));
	float wet = (1.0 - smoothstep(water_t - 0.4, water_t - band, t)) * step(t, water_t);
	float streak = 0.5 + 0.5 * sin(p.y * 0.55 - TIME * 16.0 + sin(p.x * 0.08) * 2.0);
	float a = m.a * (front * (0.42 + 0.33 * streak) + wet * 0.12 * (0.55 + 0.45 * streak));
	COLOR = vec4(water_color.rgb, clamp(a * strength, 0.0, 1.0));
}
