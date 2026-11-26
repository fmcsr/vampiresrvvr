shader_type spatial;
// Fire: a soft, turbulent flame on a particle quad that faces the camera, standing on its base (or,
// with `ball`, a round fireball around its center). Warped noise
// rises through it and its heat maps to a black-body ramp (dark red, orange, yellow, white); it is
// additive and bright, so it blooms. It cools to dull red as it ages, and fades softly where it
// meets the ground.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float intensity = 1.0;
uniform float ball = 0.0;
// Distance (m) over which it fades into the surface behind it.
uniform float soft_distance = 0.5;

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	float grow = mix(0.6, 1.15, smoothstep(0.0, 0.6, v_life));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * grow;
	float angle = INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z;
	vec2 corner = vec2(VERTEX.x, VERTEX.y + 0.5 * (1.0 - ball)) * size;
	corner = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * corner;
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec3 blackbody(float heat) {
	vec3 color = mix(vec3(0.3, 0.015, 0.0), vec3(1.0, 0.22, 0.02), smoothstep(0.0, 0.3, heat));
	color = mix(color, vec3(1.0, 0.6, 0.14), smoothstep(0.25, 0.62, heat));
	color = mix(color, vec3(1.0, 0.92, 0.72), smoothstep(0.62, 0.95, heat));
	return color * (0.12 + 1.3 * heat * heat);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME + v_seed * 17.0;
	vec2 warp = vec2(texture(noise, uv * 0.6 + vec2(v_seed * 3.0, -t * 0.5)).r,
			texture(noise, uv * 0.6 + vec2(0.5 + v_seed * 3.0, -t * 0.43)).r) - 0.5;
	vec2 q = uv + warp * 0.4;
	float n1 = texture(noise, q * vec2(1.2, 0.8) + vec2(v_seed * 5.0, -t * 0.95)).r;
	float n2 = texture(noise, q * vec2(2.5, 1.7) + vec2(v_seed * 9.0, -t * 1.9)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float shape;
	if (ball > 0.5) {
		shape = 1.0 - smoothstep(0.1, 0.5, length(uv - 0.5));
	} else {
		float x = abs(uv.x - 0.5) * 2.0;
		float width = mix(0.95, 0.2, clamp(uv.y, 0.0, 1.0));
		shape = (1.0 - smoothstep(width * 0.4, width, x)) * smoothstep(0.0, 0.1, uv.y) * (1.0 - smoothstep(0.55, 1.0, uv.y));
	}
	float heat = clamp(shape * (1.65 * n - 0.3) - v_life * 0.5 - uv.y * 0.25 * (1.0 - ball), 0.0, 1.0);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float soft = clamp((VERTEX.z - behind.z) / soft_distance, 0.0, 1.0);
	ALBEDO = blackbody(heat) * intensity * COLOR.rgb;
	ALPHA = smoothstep(0.0, 0.3, heat) * soft * smoothstep(0.0, 0.06, v_life) * (1.0 - smoothstep(0.8, 1.0, v_life)) * COLOR.a;
}
