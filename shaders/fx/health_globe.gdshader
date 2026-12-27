shader_type spatial;
// A health globe: a glassy orb of blood-red light with a slow swirl inside, a bright rim and a
// highlight, pulsing gently as it bobs above the ground. Unshaded and bright, so it reads (and
// blooms) in the dark. Each globe has its own seed (an instance uniform).
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.24, 0.0, 0.02);
uniform vec3 blood_color : source_color = vec3(0.92, 0.07, 0.05);
uniform vec3 rim_color : source_color = vec3(1.0, 0.36, 0.28);
uniform float intensity = 1.6;
// How high it bobs (in the mesh's own units) and how fast.
uniform float bob = 0.15;
uniform float bob_speed = 2.4;

instance uniform float seed = 0.0;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	VERTEX *= 1.0 + 0.05 * sin(TIME * 4.0 + seed * 6.283);
	VERTEX.y += sin(TIME * bob_speed + seed * 6.283) * bob;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	// The swirl: noise turning around the globe's vertical axis.
	float angle = atan(v_local.z, v_local.x) / 6.283 + TIME * 0.12 + seed;
	vec2 swirl_uv = vec2(angle * 2.0 + v_local.y * 0.8, v_local.y * 1.5 - TIME * 0.25);
	float swirl = texture(noise, swirl_uv).r;
	float churn = texture(noise, swirl_uv * 2.3 + vec2(TIME * 0.1, 0.0)).r;
	vec3 inside = mix(deep_color, blood_color, smoothstep(0.3, 0.8, swirl * 0.7 + churn * 0.5));
	// A soft highlight up and to the left, as if lit from within and above.
	float highlight = pow(clamp(dot(NORMAL, normalize(vec3(-0.4, 0.7, 0.6))), 0.0, 1.0), 18.0);
	ALBEDO = (mix(inside, rim_color, rim) + highlight * 0.8) * intensity;
}
