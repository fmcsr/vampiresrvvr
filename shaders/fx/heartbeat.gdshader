shader_type spatial;
// A heartbeat running out over the ground on a flat disc (Fx.flat_mesh): a ring of light with a sharp front at `radius`
// (m) that trails off inward, darker blotches in it like blood in water. Additive.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float radius = 1.0;
uniform float amount = 1.0;
uniform float brightness = 1.0;
uniform vec4 color : source_color = vec4(1.0, 0.13, 0.08, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
}

void fragment() {
	float cloud = texture(noise, local * 0.22 + 0.3).r;
	float fine = texture(noise, local * 0.7).r;
	float back = radius - length(local) + (cloud - 0.5) * 0.35;
	float front = smoothstep(0.0, 0.05, back) * exp(-max(back, 0.0) * 3.4);
	float line = exp(-pow(back / 0.04, 2.0));
	ALBEDO = color.rgb * color.rgb * brightness;
	ALPHA = clamp(front * cloud * fine * 1.5 + line * (0.2 + 0.9 * cloud), 0.0, 1.0) * amount;
}
