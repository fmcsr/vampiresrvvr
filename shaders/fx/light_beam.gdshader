shader_type spatial;
// A column of light on a cylinder (open, seen from inside and out): brightest down its middle, with
// rays of light streaming down it and a soft fade at the bottom; intensity flares it and fade hides
// it. Additive, so it blooms.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform float intensity = 3.0;
uniform float fade = 0.0;

void fragment() {
	float facing = abs(dot(NORMAL, normalize(-VERTEX)));
	float core = pow(facing, 2.5);
	float rays = texture(noise, vec2(UV.x * 4.0, UV.y * 0.6 - TIME * 2.2)).r;
	float bottom = smoothstep(1.0, 0.9, UV.y);
	float top = smoothstep(0.0, 0.35, UV.y);
	ALBEDO = color.rgb * intensity * (0.35 + 0.9 * rays) * (0.25 + core);
	ALPHA = clamp(core * 0.9 + 0.08, 0.0, 1.0) * bottom * top * (1.0 - fade);
}
