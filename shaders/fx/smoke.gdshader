shader_type spatial;
// Smoke, dust or mist: a soft, billowing puff on a particle quad that faces the camera, in its base
// colors times the particle's COLOR. Fresh soot can glow warm inside (fire_glow); every puff swells,
// turns, rises and thins out, and fades softly where it meets the ground.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 smoke_color : source_color = vec4(0.06, 0.05, 0.048, 1.0);
uniform vec4 lit_color : source_color = vec4(0.2, 0.16, 0.13, 1.0);
uniform vec4 fire_color : source_color = vec4(1.0, 0.32, 0.06, 1.0);
uniform float fire_glow = 2.2;
uniform float density = 0.8;
// Size at birth and at the end of its life, relative to the particle's size.
uniform float start_scale = 0.5;
uniform float end_scale = 1.6;
uniform float soft_distance = 0.8;

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	float grow = mix(start_scale, end_scale, 1.0 - pow(1.0 - v_life, 2.0));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * grow;
	float angle = INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z;
	vec2 corner = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (VERTEX.xy * size);
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME * 0.2 + v_seed * 11.0;
	float n1 = texture(noise, UV * 0.75 + vec2(v_seed * 4.0, t)).r;
	float n2 = texture(noise, UV * 1.6 + vec2(-t * 0.8, v_seed * 6.0)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float blob = 1.0 - smoothstep(0.2, 1.0, length(p) + (n - 0.5) * 0.7);
	float thick = blob * (0.45 + 0.9 * n);
	float top = clamp(0.5 - p.y * 0.5, 0.0, 1.0);
	vec3 color = mix(smoke_color.rgb, lit_color.rgb, clamp(n2 * 0.7 + top * 0.4 - 0.2, 0.0, 1.0));
	float fresh = 1.0 - smoothstep(0.0, 0.35, v_life);
	color += fire_color.rgb * fresh * fresh * fire_glow * blob * (1.0 - n);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float soft = clamp((VERTEX.z - behind.z) / soft_distance, 0.0, 1.0);
	ALBEDO = color * COLOR.rgb;
	ALPHA = clamp(thick * density, 0.0, 1.0) * smoothstep(0.0, 0.15, v_life) * (1.0 - smoothstep(0.5, 1.0, v_life)) * soft * COLOR.a;
}
