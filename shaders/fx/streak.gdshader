shader_type spatial;
// A spark or ember: a streak along the particle's velocity (its Y axis, whose length is the streak's
// length; X's length is its width), turned about that axis to face the camera. The head is at the
// particle, the tail trails behind and tapers. Additive and bright, so it blooms.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 head_color : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tail_color : source_color = vec4(1.0, 0.38, 0.06, 1.0);
uniform float intensity = 3.0;
// 0 for a soft glow, 1 for a crisp painted edge.
uniform float hardness = 0.0;
// Embers flicker as they cool.
uniform float flicker = 0.0;

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float streak_length = length(axis);
	vec3 along = axis / max(streak_length, 0.0001);
	vec3 to_camera = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	vec3 across = cross(along, to_camera);
	across = length(across) > 0.001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
	float shrink = 1.0 - 0.6 * v_life;
	float width = length(MODEL_MATRIX[0].xyz) * shrink;
	vec3 world = MODEL_MATRIX[3].xyz + across * VERTEX.x * width + along * (VERTEX.y - 0.5) * streak_length * shrink;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float tail = UV.y;
	float across = abs(UV.x * 2.0 - 1.0) / max(1.0 - tail * 0.85, 0.001);
	float edge = mix(0.15, 0.8, hardness);
	float shape = (1.0 - smoothstep(edge, 1.0, across)) * (1.0 - smoothstep(0.75, 1.0, tail));
	float flick = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 23.0 + v_seed * 60.0));
	vec3 color = mix(head_color.rgb, tail_color.rgb, smoothstep(0.0, 0.8, tail + v_life * 0.5));
	ALBEDO = color * intensity * COLOR.rgb * flick;
	ALPHA = shape * COLOR.a * (1.0 - smoothstep(0.7, 1.0, v_life));
}
