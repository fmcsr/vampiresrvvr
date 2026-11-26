shader_type spatial;
// A spectral weapon: see-through and glowing at its edges (fresnel) around a fainter core, with light
// running down it. dissolve (0..1) eats it away with noise. Additive, so it blooms.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float intensity = 2.0;
uniform float dissolve = 0.0;

void fragment() {
	float fresnel = pow(1.0 - abs(dot(NORMAL, normalize(-VERTEX))), 2.0);
	float run = texture(noise, vec2(UV.x * 0.5, UV.y * 0.8 + TIME * 2.5)).r;
	float keep = smoothstep(dissolve - 0.03, dissolve + 0.03, texture(noise, UV * 1.7 + 0.3).r * 0.9 + 0.05);
	ALBEDO = color.rgb * intensity * (0.22 + 1.6 * fresnel + 0.35 * run);
	ALPHA = keep;
}
