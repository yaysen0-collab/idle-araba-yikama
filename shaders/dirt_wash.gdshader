// Dirt layer: everything the water front has already passed becomes transparent,
// revealing the clean car underneath. "sweep" = 0 at the nose, 1 at the tail (normalised
// over the wash mask, left -> right in the shared 1012x720 car-layer pixel space).
shader_type canvas_item;

uniform vec2 tex_size = vec2(1012.0, 720.0);
uniform vec2 origin_px = vec2(302.0, 715.0);
uniform vec2 axis_px = vec2(173.94, -81.23);
uniform float t_min = 0.0;
uniform float t_max = 1.0;
uniform float water_t = -1.0;
uniform float edge = 0.035;

// dirt colour/strength set by the car (white = the drawing as it is)
uniform vec4 tint = vec4(1.0);

void fragment() {
	vec2 p = UV * tex_size;
	float t = (dot(p - origin_px, axis_px) / dot(axis_px, axis_px) - t_min) / (t_max - t_min);
	vec4 c = texture(TEXTURE, UV);
	c.a *= smoothstep(water_t - edge, water_t + 0.004, t);
	COLOR = c * tint;
}
