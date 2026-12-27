shader_type spatial;
// A flake of gold leaf (PowerFx's "leaf"): a ragged scrap thinner than paper that turns over and over as it
// flutters down. It's dull till a face catches the light, and then it flashes. The seed, the life (0..1), how
// long that is (s) and the spin (radians/s) come in INSTANCE_CUSTOM, the tint in COLOR.
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 gold : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform vec4 flash : source_color = vec4(1.0, 0.95, 0.78, 1.0);

varying float v_life;
varying float v_seed;
varying float v_caught;
varying vec4 v_tint;

mat3 turned(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	vec3 a = axis * (1.0 - c);
	return mat3(vec3(a.x * axis.x + c, a.x * axis.y + s * axis.z, a.x * axis.z - s * axis.y),
			vec3(a.y * axis.x - s * axis.z, a.y * axis.y + c, a.y * axis.z + s * axis.x),
			vec3(a.z * axis.x + s * axis.y, a.z * axis.y - s * axis.x, a.z * axis.z + c));
}

void vertex() {
	v_seed = INSTANCE_CUSTOM.x;
	v_life = INSTANCE_CUSTOM.y;
	v_tint = COLOR;
	vec3 axis = normalize(vec3(sin(v_seed * 91.0), 0.4 * cos(v_seed * 57.0), cos(v_seed * 91.0)));
	mat3 turn = turned(axis, v_seed * 40.0 + v_life * INSTANCE_CUSTOM.z * INSTANCE_CUSTOM.w);
	float size = length(MODEL_MATRIX[0].xyz) * (1.0 - smoothstep(0.7, 1.0, v_life));
	vec3 world = MODEL_MATRIX[3].xyz + turn * vec3(VERTEX.xy * size, 0.0);
	vec3 face = turn * vec3(0.0, 0.0, 1.0);
	// The fires and the moon stand all round it: a face flashes when it throws one of them to the eye.
	vec3 eye = normalize(INV_VIEW_MATRIX[3].xyz - world);
	vec3 thrown = reflect(-eye, face);
	v_caught = pow(abs(dot(thrown, normalize(vec3(0.5, 0.62, 0.4)))), 7.0) + 0.6 * pow(abs(dot(thrown, normalize(vec3(-0.7, 0.4, 0.2)))), 9.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(face, 0.0)).xyz);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float torn = texture(noise, UV * 0.35 + v_seed * 7.0).r;
	if (max(abs(at.x), abs(at.y)) * 0.6 + length(at) * 0.4 + (torn - 0.5) * 1.5 > 0.62) {
		discard;
	}
	float creased = texture(noise, UV * 0.9 + v_seed * 3.0).r;
	ALBEDO = v_tint.rgb * (gold.rgb * (0.22 + 0.4 * creased) + mix(gold.rgb, flash.rgb, 0.6) * v_caught * 3.4);
}
