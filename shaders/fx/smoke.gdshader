shader_type spatial;
// Smoke, dust or mist: a soft, billowing puff on a particle quad that faces the camera, in its base
// colors times the particle's COLOR. It is lit like a ball of smoke by the moon, the fires and the powers'
// own lights (at its four corners, which is cheap and smooth). Fresh soot can glow warm inside (fire_glow);
// every puff swells, turns, rises and thins out, and fades softly where it meets the ground.
render_mode blend_mix, vertex_lighting, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform,
		specular_disabled, diffuse_lambert_wrap;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 smoke_color : source_color = vec4(0.075, 0.066, 0.062, 1.0);
uniform vec4 lit_color : source_color = vec4(0.2, 0.175, 0.16, 1.0);
uniform vec4 fire_color : source_color = vec4(1.0, 0.32, 0.06, 1.0);
uniform float fire_glow = 1.6;
uniform float density = 0.8;
// Size at birth and at the end of its life, relative to the particle's size.
uniform float start_scale = 0.5;
uniform float end_scale = 1.6;
uniform float soft_distance = 0.8;
// How ragged its outline is.
uniform float ragged = 0.9;

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	float grow = mix(start_scale, end_scale, 1.0 - pow(1.0 - v_life, 2.0));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * grow;
	float angle = INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z + v_seed * 6.2832;
	vec2 corner = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (VERTEX.xy * size);
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// The corners look outward like the sides of a ball.
	NORMAL = normalize(vec3(corner / max(length(size) * 0.5, 0.001) * 0.9, 0.75));
	ROUGHNESS = 1.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME * 0.12 + v_seed * 11.0;
	// It curls: the noise is read through itself, more and more bent as the puff ages.
	vec2 bend = vec2(texture(noise, UV * 0.55 + vec2(v_seed * 3.0, t)).r, texture(noise, UV * 0.55 + vec2(t, v_seed * 5.0)).r) - 0.5;
	vec2 q = UV + bend * (0.35 + 0.35 * v_life);
	float n1 = texture(noise, q * 0.6 + vec2(v_seed * 4.0, t * 0.5)).r;
	float n2 = texture(noise, q * 1.5 + vec2(-t * 0.5, v_seed * 6.0)).r;
	float n = n1 * 0.62 + n2 * 0.38;
	float blob = 1.0 - smoothstep(0.12, 0.95, length(p) + (n - 0.5) * ragged * 1.3);
	float thick = blob * smoothstep(0.22 + 0.2 * v_life, 0.75, n + blob * 0.28);
	vec3 color = mix(smoke_color.rgb, lit_color.rgb, smoothstep(0.3, 0.7, n2 * 0.75 + n1 * 0.25));
	float fresh = 1.0 - smoothstep(0.0, 0.35, v_life);
	EMISSION = fire_color.rgb * fresh * fresh * fire_glow * blob * smoothstep(0.6, 0.3, n) * COLOR.rgb;
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float soft = clamp((VERTEX.z - behind.z) / soft_distance, 0.0, 1.0);
	ALBEDO = color * COLOR.rgb;
	ALPHA = clamp(thick * density * 1.25, 0.0, 1.0) * smoothstep(0.0, 0.12, v_life) * (1.0 - smoothstep(0.4, 1.0, v_life)) * soft * COLOR.a;
}
