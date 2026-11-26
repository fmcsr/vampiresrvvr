shader_type spatial;
// Debris: a small, lumpy chunk (rock, bone or ice, as the particle's COLOR tints it) on a particle quad
// that faces the camera. It is drawn solid and lit by the scene like a rounded lump, tumbles with its
// spin and shrinks away at the end of its life.
render_mode blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float roughness_value = 0.85;
// Glow added on top (embers in the rock, a ghostly sheen on bone).
uniform float self_glow = 0.0;

varying float v_life;
varying float v_seed;
varying float v_angle;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	float shrink = 1.0 - smoothstep(0.75, 1.0, v_life);
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * shrink;
	v_angle = INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z + v_seed * 6.2832;
	mat2 turn = mat2(vec2(cos(v_angle), sin(v_angle)), vec2(-sin(v_angle), cos(v_angle)));
	vec2 corner = turn * (VERTEX.xy * size);
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float angle = atan(p.y, p.x);
	float outline = 0.5 + 0.42 * texture(noise, vec2(cos(angle), sin(angle)) * 0.22 + v_seed * 7.0).r;
	float r = length(p);
	if (r > outline) {
		discard;
	}
	vec2 q = p / outline;
	vec2 bumps = vec2(texture(noise, UV * 0.7 + v_seed * 3.0).r, texture(noise, UV * 0.7 + v_seed * 3.0 + 0.5).r) - 0.5;
	vec3 normal = normalize(vec3(q * 0.85 + bumps * 0.9, sqrt(max(1.0 - dot(q, q) * 0.72, 0.05))));
	mat2 turn = mat2(vec2(cos(v_angle), sin(v_angle)), vec2(-sin(v_angle), cos(v_angle)));
	NORMAL = normalize(vec3(turn * normal.xy, normal.z));
	float grain = texture(noise, UV * 1.6 + v_seed * 5.0).r;
	ALBEDO = COLOR.rgb * (0.7 + 0.55 * grain);
	ROUGHNESS = roughness_value;
	EMISSION = COLOR.rgb * self_glow * (1.0 - v_life);
}
