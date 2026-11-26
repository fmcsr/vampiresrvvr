shader_type spatial;
// Lava: plates of dark, cooling crust drifting on molten rock that glows through the cracks between
// them and wells up bright where the crust breaks, laid on the world from above. The crust's surface
// is a photo-scanned rock; the cracks glow dull red into the crust next to them. Emission goes above
// 1, so it blooms.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D crust_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crust_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Voronoi cell edges (0 on an edge) and soft noise.
uniform sampler2D cells : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Metres one crust plate pattern covers, and how fast it drifts (m/s).
uniform float tile = 5.0;
uniform vec2 flow = vec2(0.05, 0.02);
// How much is crust (0: all molten, 1: nearly all crust), and how bright the molten rock is.
uniform float crust_amount = 0.55;
uniform float intensity = 4.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.2, 0.03, 1.0);
uniform float crust_darkness = 0.3;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

void fragment() {
	vec2 drift = flow * TIME;
	vec2 p = (world.xz + drift) / tile;
	float warp = texture(noise, p * 0.45 - drift * 0.01).r;
	vec2 q = p + (warp - 0.5) * 0.35;
	float edge = texture(cells, q).r;
	float n = texture(noise, q * 1.6 + 0.3).r;
	float crust = smoothstep(0.05, 0.16, edge) * smoothstep(1.0 - crust_amount - 0.12, 1.0 - crust_amount + 0.12, n * 0.8 + edge * 0.45);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.4 + n * 14.0);
	float seam = 1.0 - smoothstep(0.0, 0.1, edge);
	vec3 molten = mix(glow_color.rgb, hot_color.rgb, clamp(seam * 0.7 + (1.0 - n) * 0.5, 0.0, 1.0));
	float underglow = (1.0 - smoothstep(0.08, 0.3, edge)) * crust;
	ALBEDO = texture(crust_albedo, q * 0.9).rgb * crust_darkness * crust;
	EMISSION = (molten * (1.0 - crust) + glow_color.rgb * 0.35 * underglow) * intensity * pulse;
	ROUGHNESS = mix(0.3, 0.92, crust);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(crust_normal, q * 0.9).rgb, crust);
}
