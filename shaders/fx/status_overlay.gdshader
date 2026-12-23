shader_type spatial;
// A status drawn over an enemy (its material_overlay): a cover in core_color with a rim of light in
// `color` (fresnel), plus, when asked, an uneven crust with a web of cracks (ice) or fire creeping up the
// body (burning).
// Colors above 1 bloom.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(0.85, 0.96, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.45, 0.7, 0.95, 1.0);
// How much of the body the cover hides, how strong the rim is, and the brightness of the light.
uniform float base = 0.35;
uniform float rim = 0.6;
uniform float glow = 1.0;
uniform float cracks = 0.0;
uniform float fire = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fresnel = pow(1.0 - abs(dot(NORMAL, normalize(-VERTEX))), 2.0);
	float crack = (1.0 - smoothstep(0.0, 0.07, texture(cells, world.xz * 0.9 + vec2(world.y * 0.7, 0.0)).r)) * cracks;
	float flame = 0.0;
	if (fire > 0.0) {
		float rising = texture(noise, world.xz * 0.7 + vec2(0.0, world.y * 0.9 - TIME * 1.6)).r;
		flame = smoothstep(0.55, 0.8, rising) * fire;
	}
	// Ice is a crust: thick and pale in places, elsewhere thin and dark enough to see the body in it.
	float frost = texture(noise, world.xz * 0.8 + vec2(world.y * 0.5, world.y * 0.9)).r;
	float crust = mix(1.0, smoothstep(0.3, 0.68, frost), clamp(cracks, 0.0, 1.0));
	float light = clamp(fresnel * rim + crack * mix(1.0, 0.6, clamp(cracks, 0.0, 1.0)) + flame, 0.0, 1.0);
	ALBEDO = mix(core_color.rgb * mix(0.3, 1.0, crust), color.rgb * glow, light);
	ALPHA = clamp(base * mix(0.8, 1.15, crust) + fresnel * rim * 0.6 + crack * 0.4 + flame * 0.7, 0.0, 1.0);
}
