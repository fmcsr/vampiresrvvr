shader_type spatial;
// Heat haze on a flat slice that opens toward -Z (Fx.flat_mesh): the ground
// behind the wave's front shimmers, as the scene behind it is redrawn with a small, rising,
// wobbling offset. Drawn before the other effects (a lower render priority) so it never smears them.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float half_angle = 0.7;
uniform float front = 0.0;
// Offset in screen units at full strength, and how much is left (1 fresh, 0 gone).
uniform float strength = 0.008;
uniform float amount = 1.0;

varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float r = length(local);
	float angle = atan(local.x, -local.y);
	float to_side = half_angle > 3.14 ? 99.0 : (half_angle - abs(angle)) * r;
	float region = smoothstep(-0.4, 0.8, front - r) * smoothstep(0.0, 0.8, to_side) * smoothstep(0.3, 1.2, r);
	vec2 wobble = vec2(texture(noise, world * 0.55 + vec2(0.0, TIME * 1.3)).r,
			texture(noise, world * 0.55 + vec2(0.41, TIME * 1.0)).r) - 0.5;
	ALBEDO = textureLod(screen_texture, SCREEN_UV + wobble * strength * region * amount, 0.0).rgb;
	ALPHA = region * amount;
}
