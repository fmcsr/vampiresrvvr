shader_type spatial;
// Wind that sweeps dust round over the ground about someone (on a flat disc, Fx.flat_mesh): pale streaks wind in a
// spiral that turns with `turn` (radians) and lie thickest near its rim (room, m). strength is how much of it there
// is (0..1). It's dust, lit by whatever lights the ground.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float room = 3.6;
uniform float turn = 0.0;
uniform float strength = 0.0;
uniform float seed = 0.0;
uniform vec4 dust_color : source_color = vec4(0.52, 0.45, 0.37, 1.0);

varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float r = length(local) / room;
	float around = (atan(local.y, local.x) + turn) / 6.2832;
	float wound = around + log(r + 0.12) * 0.42;
	// (A fixed level of the noise: where the angle jumps from one end to the other the picker would see a seam.)
	float broad = textureLod(noise, vec2(wound * 2.0 + seed, r * 0.32 + seed), 1.0).r;
	float fine = textureLod(noise, vec2(wound * 9.0, r * 1.9 + seed * 2.0), 0.0).r;
	float puffs = texture(noise, world * 0.21 + seed).r * 0.6 + texture(noise, world * 0.63 - TIME * 0.35).r * 0.5;
	float streaks = smoothstep(0.46, 0.92, broad * 0.6 + fine * 0.5);
	float body = smoothstep(0.1, 0.55, r) * (1.0 - smoothstep(0.55, 1.0, r + (broad - 0.5) * 0.45));
	ALBEDO = dust_color.rgb * (0.7 + 0.6 * fine);
	ROUGHNESS = 1.0;
	ALPHA = clamp((streaks * smoothstep(0.35, 0.75, puffs) + 0.12 * broad) * body * strength * 0.85, 0.0, 0.65);
}
