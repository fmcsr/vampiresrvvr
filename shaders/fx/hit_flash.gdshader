shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// A blow felt: light in `color` catching a body's edges (and a little of the rest), fading with `strength`,
// so what's under it still looks like itself: a thin rim, or bones (all edge) turn to plaster and a dark
// coat to a red shape. An overlay on a body's meshes.

uniform vec4 color : source_color = vec4(1.0, 0.9, 0.8, 1.0);
uniform float strength = 1.0;
// How much of the light falls on what faces the camera.
uniform float inside = 0.03;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	ALBEDO = color.rgb * color.a * (inside + edge) * strength;
}
