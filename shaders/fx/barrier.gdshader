shader_type spatial;
// A barrier around the hero, on a sphere: nearly clear in the middle and glowing toward its rim
// (fresnel), with a faint web of cracks drifting over it. hit flashes it when it absorbs a blow;
// fade hides it. Additive.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(0.86, 0.95, 0.74, 1.0);
uniform float intensity = 0.7;
uniform float hit = 0.0;
uniform float fade = 0.0;

void fragment() {
	float fresnel = pow(1.0 - abs(dot(NORMAL, normalize(-VERTEX))), 2.6);
	float web = 1.0 - smoothstep(0.0, 0.06, texture(cells, UV * vec2(5.0, 2.5) + vec2(TIME * 0.04, 0.0)).r);
	float glow = fresnel * (0.4 + 0.6 * web + 0.8 * hit) + hit * 0.25 * web;
	ALBEDO = color.rgb * intensity * (1.0 + 1.2 * hit);
	ALPHA = clamp(glow, 0.0, 1.0) * (1.0 - fade);
}
