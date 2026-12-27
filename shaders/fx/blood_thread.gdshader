shader_type spatial;
// The threads of blood of the Blood Bond, all of them one MultiMesh of strips (UV.x along each, UV.y across). Each runs
// between the hero's chest (`heart`, world space) and the wound it comes from (INSTANCE_CUSTOM.xyz; w: when it set out,
// by the clock `now`), bent to its own side: a head that shoots ahead, and a tail that follows it home. COLOR says how
// far it bends to the side and up (0..1), how wide it is (m) and which way it runs (a: 1 out of him).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 heart = vec3(0.0);
uniform float now = 0.0;
// How long it's on its way (s), and how many times that until its tail is home too.
uniform float travel = 0.34;
uniform float tail = 1.8;
uniform vec4 dark : source_color = vec4(0.36, 0.0, 0.004, 1.0);
uniform vec4 bright : source_color = vec4(1.0, 0.16, 0.09, 1.0);

varying float v_seed;
varying float v_at;

vec3 way(vec3 a, vec3 b, float t, vec2 lean) {
	vec3 along = b - a;
	vec3 side = normalize(cross(along, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0)) * (lean.x - 0.5) * 2.0;
	float far = length(along);
	vec3 p1 = a + along * 0.28 + side * far * 0.42 + vec3(0.0, 0.25 + lean.y * 0.9, 0.0);
	vec3 p2 = a + along * 0.80 + side * far * 0.24 + vec3(0.0, 0.10 + lean.y * 0.5, 0.0);
	float s = 1.0 - t;
	return a * s * s * s + p1 * 3.0 * s * s * t + p2 * 3.0 * s * t * t + b * t * t * t;
}

void vertex() {
	float age = (now - INSTANCE_CUSTOM.w) / travel;
	float head = clamp(age, 0.0, 1.0);
	head = head * (0.45 + 0.55 * head);
	float end = clamp((age - 0.55) / (tail - 0.55), 0.0, 1.0);
	float t = mix(end * end, head, UV.x);
	vec3 a = mix(INSTANCE_CUSTOM.xyz, heart, COLOR.a);
	vec3 b = mix(heart, INSTANCE_CUSTOM.xyz, COLOR.a);
	vec3 at = (VIEW_MATRIX * vec4(way(a, b, t, COLOR.rg), 1.0)).xyz;
	vec3 ahead = (VIEW_MATRIX * vec4(way(a, b, t + 0.02, COLOR.rg), 1.0)).xyz;
	vec3 across = normalize(cross(ahead - at, at) + vec3(0.0, 0.00001, 0.0));
	float wide = COLOR.b * pow(max(sin(3.1416 * clamp(UV.x * 0.9 + 0.08, 0.0, 1.0)), 0.0), 0.7);
	// (Out of the air, it's put behind the camera.)
	VERTEX = age > 0.0 && age < tail ? at + across * (UV.y * 2.0 - 1.0) * wide : vec3(0.0, 0.0, 5.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_seed = fract(COLOR.r * 7.3 + COLOR.g * 3.1);
	v_at = t;
}

void fragment() {
	float middle = 1.0 - abs(UV.y * 2.0 - 1.0);
	float run = texture(noise, vec2(v_at * 0.9 - now * 1.3 + v_seed, UV.y * 0.3 + v_seed)).r;
	float body = smoothstep(0.0, 0.55, middle + (run - 0.5) * 0.8);
	float core = smoothstep(0.45, 1.0, middle * (0.55 + 0.75 * run)) * smoothstep(0.0, 0.5, UV.x);
	ALBEDO = mix(dark.rgb, bright.rgb * 1.5, core);
	ALPHA = clamp(body * (0.55 + 0.45 * run) + core, 0.0, 1.0) * smoothstep(0.0, 0.12, UV.x);
}
