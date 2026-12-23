shader_type spatial;
// A ghost's first pass: draws nothing, only its depth, so that ghost.gdshader, after it, shows the bones in front
// and not every rib behind them, which piled up into a white glare.
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

#include "ghost.gdshaderinc"

void fragment() {
	if (left_of_it(UV) < 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
