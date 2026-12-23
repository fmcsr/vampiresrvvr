shader_type spatial;
// Coals and clinker. The red of a lump's vertex color says how hot it is: a cold one is black and ashy,
// a warmer one glows dull red through its cracks, the hottest burn orange to yellow. The glow breathes
// slowly, every spot in its own time. Emission goes above 1, so the heart of a fire blooms.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float energy = 2.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.46, 0.11, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.17, 0.018, 1.0);
uniform vec4 deep_color : source_color = vec4(0.4, 0.03, 0.004, 1.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float grain = texture(noise, UV * 0.9).r;
	float slow = texture(noise, world.xz * 0.35 + vec2(TIME * 0.05, TIME * 0.031)).r;
	float heat = clamp(COLOR.r * (0.75 + 0.6 * slow) + (grain - 0.5) * 0.55 * smoothstep(0.0, 0.25, COLOR.r), 0.0, 1.0);
	// Ash gathers where a coal has cooled.
	ALBEDO = mix(vec3(0.02, 0.018, 0.017), vec3(0.075, 0.07, 0.065), smoothstep(0.55, 0.8, grain) * (1.0 - heat));
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
	vec3 glow = mix(deep_color.rgb, glow_color.rgb, smoothstep(0.2, 0.55, heat));
	glow = mix(glow, hot_color.rgb, smoothstep(0.6, 1.0, heat));
	EMISSION = glow * energy * smoothstep(0.12, 0.95, heat);
}
