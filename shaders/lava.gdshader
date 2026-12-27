shader_type spatial;
// Lava. Rafts of black crust drift on the melt, crowding each other: the cracks between them glow, white-hot where
// they gape and dull red where they've nearly closed, and here and there the melt lies open in ropes and folds. The
// heat comes and goes in slow waves, and everything bends a little as it moves, so no crack keeps its shape. In a
// channel (its mesh carries UVs: metres along and across it in UV, and 0 at one bank to 1 at the other in UV2.x) it
// flows along it between shelves of older crust that cling to the banks, torn off them along a glowing line. Without
// channel UVs (the sea far below) it drifts across the world. The two maps come from art/blender/lava_maps.py.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D heat_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// true: flows along the mesh's channel UVs; false: drifts across the world by world_flow (m/s).
uniform bool channel = true;
uniform vec2 world_flow = vec2(0.05, 0.02);
// How big one tile of the maps is (m), and how fast the rafts drift down a channel (m/s).
uniform float tile = 5.0;
uniform float flow = 0.14;
// How far the shelves reach in from the banks (m).
uniform float shelf = 0.42;
// How hot it runs (1: as the maps say), and how brightly it glows.
uniform float heat = 1.0;
uniform float glow = 1.0;
uniform vec4 white_hot : source_color = vec4(1.0, 0.76, 0.34, 1.0);
uniform vec4 orange_hot : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform vec4 red_hot : source_color = vec4(0.72, 0.07, 0.008, 1.0);
uniform vec4 crust_color : source_color = vec4(0.17, 0.155, 0.15, 1.0);

varying vec3 world;
varying vec2 along_across;
varying float bank_share;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// (glTF turns v upside down.)
	along_across = vec2(UV.x, 1.0 - UV.y);
	bank_share = UV2.x;
}

// What a body this hot (0..1) sends out.
vec3 glowing(float t) {
	vec3 light = red_hot.rgb * smoothstep(0.04, 0.45, t) * 0.55;
	light = mix(light, orange_hot.rgb * 1.05, smoothstep(0.32, 0.68, t));
	return mix(light, white_hot.rgb * 1.75, smoothstep(0.68, 1.0, t));
}

void fragment() {
	vec2 p = channel ? along_across : world.xz;
	vec2 dir = channel ? vec2(1.0, 0.0) : normalize(world_flow);
	float speed = channel ? flow : length(world_flow);
	// (m to the nearer bank)
	float width = along_across.y / max(bank_share, 0.001);
	float to_bank = channel ? min(along_across.y, width - along_across.y) : 1000.0;

	// The rafts, and the slow bending of everything.
	vec2 slow = p / (tile * 1.7);
	vec2 bend = vec2(texture(noise, slow + vec2(TIME * 0.0050, 0.13)).r, texture(noise, slow + vec2(0.61, -TIME * 0.0043)).r) - 0.5;
	vec2 uv = (p - dir * speed * TIME) / tile + bend * 0.11;
	vec3 crust = texture(relief, uv).rgb;
	vec3 melt = texture(heat_map, uv).rgb;
	// The ropes of the open melt run faster than the rafts.
	float ropes = texture(heat_map, (p - dir * speed * 2.4 * TIME) / (tile * 0.8) + bend * 0.3).b;
	float wave = texture(noise, p / (tile * 2.6) - dir * TIME * 0.013).r;
	float beat = texture(noise, p / (tile * 0.9) + vec2(0.4, TIME * 0.03)).r;
	float hot = melt.r * mix(1.0, 0.5 + 0.62 * ropes, smoothstep(0.55, 0.95, melt.r));
	hot *= 0.55 + 0.55 * smoothstep(0.2, 0.75, wave) + 0.24 * (beat - 0.5) + 0.12 * (melt.g - 0.5);

	// The shelves at the banks don't move, and hardly glow.
	if (to_bank < shelf * 2.2) {
		vec2 still = p / (tile * 0.82) + vec2(0.31, 0.57);
		vec3 old_crust = texture(relief, still).rgb;
		vec3 old_melt = texture(heat_map, still).rgb;
		float ragged = (texture(noise, p * 0.31).r - 0.5) * 1.1 + (old_crust.b - 0.5) * 0.35;
		float line = to_bank - shelf * (1.0 + ragged);
		float on_shelf = 1.0 - smoothstep(-0.02, 0.05, line);
		float torn = exp(-pow(abs(line) / 0.055, 1.4)) * smoothstep(0.32, 0.62, wave * 0.5 + beat * 0.6);
		crust = mix(crust, old_crust, on_shelf);
		hot = mix(hot, old_melt.r * 0.5 * smoothstep(0.02, shelf, to_bank), on_shelf);
		hot = max(hot, torn * 0.85);
		crust.b = mix(crust.b, min(crust.b + 0.15, 1.0), on_shelf);
	}
	hot = clamp(hot * heat, 0.0, 1.0);

	// The way along the channel, for the crust's normal.
	vec3 over_x = dFdx(VERTEX);
	vec3 over_y = dFdy(VERTEX);
	vec2 step_x = dFdx(p);
	vec2 step_y = dFdy(p);
	vec3 along = normalize(over_x * step_y.y - over_y * step_x.y);
	vec3 across = normalize(over_y * step_x.x - over_x * step_y.x);
	vec3 bump = crust.rgb * 2.0 - 1.0;
	bump.z = sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.05));
	bump.xy *= 1.0 - 0.7 * smoothstep(0.4, 0.9, hot);
	NORMAL = normalize(along * bump.x - across * bump.y + NORMAL * bump.z);

	float fine = texture(noise, p * 0.9).r;
	ALBEDO = crust_color.rgb * (0.35 + 1.0 * crust.b) * (0.7 + 0.6 * fine) * (1.0 - smoothstep(0.2, 0.7, hot));
	ROUGHNESS = mix(0.68, 0.45, fine);
	SPECULAR = 0.45;
	EMISSION = glowing(hot) * glow;
}
