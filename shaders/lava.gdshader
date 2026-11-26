shader_type spatial;
// Lava. In a channel (its mesh carries UVs: metres along and across it in UV, and 0 at one bank to 1
// at the other in UV2.x) it flows along the channel: rafts of black crust drift down it, crowding
// the banks, molten rock glows through the cracks between them, and down the middle it runs open,
// bright and streaked, fastest at the center, where hot spots well up and fade. Without channel UVs
// (the sea far below) it drifts the same way across the world, mostly crusted over. The crust's
// surface is a photo-scanned rock; its edges glow dull red. Emission goes above 1, so it blooms.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D crust_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crust_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Voronoi cell edges (0 on an edge) and soft noise, about four features across each.
uniform sampler2D cells : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// true: flows along the mesh's channel UVs; false: drifts across the world by world_flow (m/s).
uniform bool channel = true;
uniform vec2 world_flow = vec2(0.05, 0.02);
// How big a crust raft is (m), how fast the rafts drift and how fast the open melt runs in the
// middle of a channel (m/s).
uniform float plate_size = 1.4;
uniform float crust_speed = 0.16;
uniform float melt_speed = 0.45;
// Share of the surface crusted over in the middle and at the banks (the sea uses crust_middle).
uniform float crust_middle = 0.4;
uniform float crust_banks = 0.9;
uniform float intensity = 4.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.78, 0.32, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.3, 0.05, 1.0);
uniform vec4 deep_color : source_color = vec4(0.35, 0.03, 0.005, 1.0);
uniform float crust_darkness = 0.22;

varying vec3 world;
varying vec2 along_across;
varying float bank_share;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	along_across = UV;
	bank_share = UV2.x;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

// Streaks of open melt drifting by `offset` (m): hot threads stretched along the flow.
float melt_streaks(vec2 p, vec2 offset) {
	vec2 q = (p - offset) / (plate_size * 4.0);
	float threads = texture(noise, vec2(q.x * 0.3, q.y * 2.2)).r;
	float swirl = texture(noise, q * 1.3 + vec2(0.37, 0.71)).r;
	return clamp(threads * 0.75 + swirl * 0.45 - 0.2, 0.0, 1.0);
}

void fragment() {
	vec2 p = channel ? along_across : world.xz;
	float share = channel ? bank_share : 0.5;
	vec2 dir = channel ? vec2(1.0, 0.0) : normalize(world_flow);
	// 1 in the middle of a channel, 0 at its banks.
	float middle = 1.0 - abs(share * 2.0 - 1.0);

	// Crust rafts drift down the channel together, wobbling a little as they go.
	float raft_speed = channel ? crust_speed : length(world_flow);
	vec2 raft = (p - dir * raft_speed * TIME) / (plate_size * 4.0);
	vec2 wobble = vec2(texture(noise, raft * 0.5 + TIME * 0.01).r, texture(noise, raft * 0.5 + 0.5).r) - 0.5;
	vec2 q = raft + wobble * 0.18;
	float edge = texture(cells, q).r;
	// Where the crust holds: more of it at the banks, in patches along the channel.
	float coverage = mix(crust_banks, crust_middle, smoothstep(0.15, 1.0, middle));
	float patches = smoothstep(0.2, 0.8, texture(noise, q * 0.45 + 0.13).r);
	float crust = smoothstep(0.05, 0.13, edge) * smoothstep(1.0 - coverage - 0.08, 1.0 - coverage + 0.08, patches);

	// The open melt runs faster in the middle; two phases cross-fade so its streaks never stretch.
	float melt_speed_here = channel ? melt_speed * (0.35 + 0.65 * middle * middle) : length(world_flow) * 2.0;
	float period = 5.0;
	float phase0 = fract(TIME / period);
	float phase1 = fract(TIME / period + 0.5);
	float weight = abs(phase0 * 2.0 - 1.0);
	vec2 shift0 = dir * melt_speed_here * phase0 * period;
	vec2 shift1 = dir * melt_speed_here * phase1 * period + vec2(plate_size * 1.7, plate_size * 0.9);
	float streaks = mix(melt_streaks(p, shift0), melt_streaks(p, shift1), weight);
	// Hot spots well up in the open melt and fade.
	float bubbles = texture(noise, p / (plate_size * 2.0) + vec2(TIME * 0.02, -TIME * 0.015)).r;
	float boil = smoothstep(0.68, 0.85, bubbles) * (0.5 + 0.5 * sin(TIME * 2.3 + bubbles * 31.0));
	float heat = clamp(streaks * 1.05 + middle * 0.15 + boil * 0.6 - 0.1, 0.0, 1.0);
	vec3 molten = mix(deep_color.rgb, glow_color.rgb, smoothstep(0.12, 0.5, heat));
	molten = mix(molten, hot_color.rgb, smoothstep(0.6, 1.0, heat));
	// A thin skin cooling on the open melt, torn by the flow.
	float skin = smoothstep(0.52, 0.74, mix(melt_streaks(p * 1.9, shift0 * 1.9), melt_streaks(p * 1.9, shift1 * 1.9), weight));
	molten *= 1.0 - skin * (1.0 - boil) * 0.6;

	// Cracks between the rafts glow, and the rafts' edges glow dull red.
	float seam = 1.0 - smoothstep(0.0, 0.07, edge);
	float rim = (1.0 - smoothstep(0.04, 0.14, edge)) * crust;
	float flicker = 0.9 + 0.1 * sin(TIME * 1.7 + patches * 12.0);
	ALBEDO = texture(crust_albedo, q * 2.2).rgb * crust_darkness * crust;
	EMISSION = (molten * (1.0 - crust) + glow_color.rgb * (seam * 0.6 * crust + rim * 0.15)) * intensity * flicker;
	ROUGHNESS = mix(0.35, 0.92, crust);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(crust_normal, q * 2.2).rgb, crust);
}
