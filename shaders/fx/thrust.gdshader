shader_type spatial;
// The light of a thrust (SwordSwingFx): a lance along UV.x from the hand to its reach that shoots out
// with the point (head 0..1) and thins away behind it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float head = 0.0;
uniform float tail = 0.9;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform vec4 color : source_color = vec4(0.42, 0.56, 0.86, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float reached = clamp(head, 0.0, 1.0);
	float at = UV.x / max(reached, 0.001);
	float across = abs(UV.y * 2.0 - 1.0);
	// A spearhead: widest a little behind the point, drawn out thin to the hand.
	float width = smoothstep(0.0, 0.72, at) * (1.0 - smoothstep(0.80, 1.0, at)) * (1.0 - fade * 0.75);
	float lines = texture(noise, vec2(UV.y * 1.4 + seed, UV.x * 0.25 - head * 0.3 + seed)).r;
	float body = 1.0 - smoothstep(width * 0.35, width * 0.95 + 0.02, across);
	float core = 1.0 - smoothstep(0.0, width * 0.3 + 0.02, across);
	float shown = step(at, 1.0) * step(0.001, reached);
	ALBEDO = mix(color.rgb, edge_color.rgb, core) * intensity * (1.0 + core * 1.5);
	ALPHA = clamp(body * (0.35 + lines * 0.7) + core, 0.0, 1.0) * shown * (1.0 - fade);
}
