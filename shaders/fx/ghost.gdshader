shader_type spatial;
// The ghost torn out of a body: pale and see-through, brighter at its edges (fresnel), with light running up it.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "ghost.gdshaderinc"

uniform vec4 color : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
	float run = texture(noise, vec2(UV.x * 0.5, UV.y * 0.8 + TIME * 2.5)).r;
	// (Squared, the color keeps its hue where it's bright.)
	ALBEDO = mix(color.rgb * color.rgb, color.rgb, edge) * intensity * (0.3 + 1.1 * edge + 0.3 * run);
	ALPHA = left_of_it(UV) * clamp(0.12 + 0.6 * edge + 0.25 * run * run, 0.0, 1.0);
}
