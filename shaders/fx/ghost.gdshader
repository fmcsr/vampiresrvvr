shader_type spatial;
// The ghost torn out of a body, or of a weapon: pale and see-through, brighter at its edges (fresnel), with light
// running up it. What's below `above` (m up its own y) isn't there yet.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "ghost.gdshaderinc"

uniform vec4 color : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float intensity = 1.0;
// How much of it shows where it's seen face on.
uniform float solid = 0.12;
uniform float above = -100.0;

varying float up;

void vertex() {
	up = VERTEX.y;
}

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
	float run = texture(noise, vec2(UV.x * 0.5, UV.y * 0.8 + TIME * 2.5)).r;
	// (Squared, the color keeps its hue where it's bright.)
	ALBEDO = mix(color.rgb * color.rgb, color.rgb, edge) * intensity * (0.3 + 1.1 * edge + 0.3 * run);
	ALPHA = left_of_it(UV) * clamp(solid + 0.6 * edge + 0.25 * run * run, 0.0, 1.0) * smoothstep(above, above + 0.25, up);
}
