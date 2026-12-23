shader_type spatial;
// The string of Piercing Arrow's bow (HeroBow): a thread of light.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.62, 0.92, 0.72, 1.0);
uniform float strength = 1.0;

void fragment() {
	ALBEDO = color.rgb * (0.6 + strength * 1.6);
	ALPHA = clamp(strength, 0.0, 1.0);
}
