shader_type spatial;
// Fire: real fire, simulated and rendered in Blender (art/blender/fire_flipbook.py), on a particle
// quad that faces the camera. A flame stands on its base and plays the flame flipbook: a small fire
// that catches, licks upward in tongues and burns out. With `ball` the quad is centered instead and
// plays the burst flipbook: fuel flung out in every direction that blooms into a fireball and burns
// away. A flipbook holds the fire seen from two sides (its red and green channels); each particle
// plays it over its life, blending from frame to frame, as one of four fires (either side, or its
// mirror image), a flame from a start of its own. Its heat maps to a black-body ramp (dark red,
// orange, yellow, white); it is additive and bright, so it blooms. It cools to dull red as it ages,
// fades in and out softly, and fades where it meets the ground.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Both flipbooks are set as the shader's defaults (PowerFx).
uniform sampler2D flipbook : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D burst : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float intensity = 1.0;
uniform float ball = 0.0;
// Distance (m) over which it fades into the surface behind it.
uniform float soft_distance = 0.15;
// The flipbooks: frames across and down and how many there are; where the flame's base sits in its
// frame (a share of the height above the bottom edge).
uniform vec2 grid = vec2(8.0, 5.0);
uniform float frame_count = 40.0;
uniform vec2 burst_grid = vec2(8.0, 4.0);
uniform float burst_frame_count = 28.0;
uniform float base = 0.02;
// The quad's size as a share of the particle's (the fire fills only part of its frame).
uniform vec2 quad_scale = vec2(1.3, 1.3);
// The latest share of the flame flipbook a flame may start at.
uniform float start_spread = 0.2;
// How hot the fire burns (above 1 hotter), and how much cooler it is at the end of its life.
uniform float heat_scale = 1.1;
uniform float cooling = 0.3;
// How much smaller it starts than it ends (0 for the same size all its life).
uniform float swell = 0.0;

varying float v_life;
// Channel (0 red, 1 green), mirrored (0 or 1), and the blend from the first frame to the next.
varying vec3 v_look;
// The two frames' cells: column and row of each.
varying vec4 v_frames;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	// Particles from a plain process material all have seed 0 (their angle), so their index adds one.
	float seed = fract(INSTANCE_CUSTOM.x + float(INSTANCE_ID) * 0.618034);
	vec2 cells = mix(grid, burst_grid, ball);
	float count = mix(frame_count, burst_frame_count, ball);
	float start = hash(seed * 61.7 + 3.1) * start_spread * (1.0 - ball);
	float at = mix(start, 1.0, clamp(v_life, 0.0, 1.0)) * (count - 1.0);
	float first = floor(at);
	float next = min(first + 1.0, count - 1.0);
	v_look = vec3(step(0.5, hash(seed * 17.3 + 1.7)), step(0.5, hash(seed * 29.9 + 5.3)), at - first);
	v_frames = vec4(mod(first, cells.x), floor(first / cells.x), mod(next, cells.x), floor(next / cells.x));
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * quad_scale * (1.0 - swell * pow(1.0 - v_life, 3.0));
	float angle = INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z;
	vec2 corner = vec2(VERTEX.x, VERTEX.y + (0.5 - base) * (1.0 - ball)) * size;
	corner = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * corner;
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec3 blackbody(float heat) {
	vec3 color = mix(vec3(0.3, 0.015, 0.0), vec3(1.0, 0.2, 0.02), smoothstep(0.0, 0.3, heat));
	color = mix(color, vec3(1.0, 0.5, 0.09), smoothstep(0.25, 0.62, heat));
	color = mix(color, vec3(1.0, 0.86, 0.55), smoothstep(0.62, 0.95, heat));
	return color * (0.05 + 1.6 * heat * heat * heat);
}

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, v_look.y), UV.y);
	vec2 cells = mix(grid, burst_grid, ball);
	vec2 first_uv = (v_frames.xy + uv) / cells;
	vec2 next_uv = (v_frames.zw + uv) / cells;
	vec4 frames;
	if (ball > 0.5) {
		frames = vec4(texture(burst, first_uv).rg, texture(burst, next_uv).rg);
	} else {
		frames = vec4(texture(flipbook, first_uv).rg, texture(flipbook, next_uv).rg);
	}
	vec2 channel = vec2(1.0 - v_look.x, v_look.x);
	float heat = mix(dot(frames.xy, channel), dot(frames.zw, channel), v_look.z) * heat_scale * (1.0 - cooling * v_life);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float soft = clamp((VERTEX.z - behind.z) / soft_distance, 0.0, 1.0);
	ALBEDO = blackbody(heat) * intensity * COLOR.rgb;
	ALPHA = smoothstep(0.06, 0.3, heat) * soft * smoothstep(0.0, 0.08, v_life) * (1.0 - smoothstep(0.85, 1.0, v_life)) * COLOR.a;
}
