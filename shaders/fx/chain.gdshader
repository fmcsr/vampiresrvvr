shader_type spatial;
// A spectral chain from `start` to `end` (world space), drawn on a quad that turns about its length to
// face the camera: oval links, one face-on and the next edge-on, glowing in `color` with light running
// along them. reach (0..1) draws it out from the start; fade hides it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 start = vec3(0.0);
uniform vec3 end = vec3(0.0, 0.0, -1.0);
uniform float width = 0.32;
uniform float reach = 1.0;
uniform float fade = 0.0;
uniform float link = 0.3;
uniform vec4 color : source_color = vec4(0.45, 0.9, 1.0, 1.0);
uniform float intensity = 2.2;

varying float v_length;

void vertex() {
	vec3 tip = mix(start, end, reach);
	vec3 axis = tip - start;
	v_length = max(length(axis), 0.001);
	vec3 along = axis / v_length;
	vec3 middle = (start + tip) * 0.5;
	vec3 to_camera = normalize(INV_VIEW_MATRIX[3].xyz - middle);
	vec3 across = cross(along, to_camera);
	across = length(across) > 0.001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
	vec3 world = middle + across * VERTEX.x * width + along * VERTEX.y * v_length;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// One link centered `offset` m along the chain: an oval ring face-on, or a slim bar edge-on.
float link_shape(vec2 p, float offset, bool face_on) {
	vec2 q = vec2(p.x, p.y - offset);
	if (face_on) {
		float oval = length(q / vec2(width * 0.34, link * 0.62));
		return 1.0 - smoothstep(0.12, 0.26, abs(oval - 0.78));
	}
	float bar = length(q / vec2(width * 0.09, link * 0.6));
	return 1.0 - smoothstep(0.75, 1.0, bar);
}

void fragment() {
	float along = (1.0 - UV.y) * v_length;
	vec2 p = vec2((UV.x - 0.5) * width, along);
	float index = floor(along / link);
	float shape = 0.0;
	for (float i = index - 1.0; i <= index + 1.0; i += 1.0) {
		shape = max(shape, link_shape(p, (i + 0.5) * link, mod(i, 2.0) < 0.5));
	}
	float shimmer = 0.65 + 0.35 * sin(along * 5.0 - TIME * 14.0);
	ALBEDO = color.rgb * intensity * shimmer;
	ALPHA = clamp(shape, 0.0, 1.0) * (1.0 - fade) * smoothstep(0.0, 0.15, along);
}
