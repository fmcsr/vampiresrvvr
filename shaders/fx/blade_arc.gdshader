shader_type spatial;
// Whirlwind's blade trail on a flat ring around the hero (Fx.flat_mesh): steely streaks that sweep
// round with the spin, each brightest at its leading edge and fading behind it, with fine lines of
// motion through them. turn is the leading blade's angle (radians, measured from -Z toward +X); the
// blades sweep toward smaller angles, as the hero spins (a turn about +Y). fade hides it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float turn = 0.0;
// Number of blade trails around the ring, and how far round each one's tail reaches (0..1).
uniform float blades = 2.0;
uniform float tail = 0.6;
uniform float fade = 0.0;
// 0: brightest across the middle of the ring; 1: brightest toward its outer edge, where a blade's
// tip moves fastest. line_contrast is how strongly the fine lines of motion show.
uniform float outer_bias = 0.0;
// The slice's half angle (PI for a full ring): the trail fades out toward a slice's ends.
uniform float half_angle = 3.1416;
uniform float line_contrast = 1.0;
uniform vec4 color : source_color = vec4(0.82, 0.9, 1.0, 1.0);
uniform float intensity = 1.6;

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

void fragment() {
	float angle = atan(local.x, -local.y);
	float phase = fract((angle - turn) / 6.2832 * blades);
	float trail = pow(1.0 - smoothstep(0.0, tail, phase), 2.6);
	float lead = 1.0 - smoothstep(0.0, mix(0.02, 0.05, outer_bias), phase);
	float r = clamp(UV.y, 0.0, 1.0);
	float across = mix(pow(sin(r * 3.1416), 1.5), smoothstep(0.0, 0.8, r) * (1.0 - smoothstep(0.88, 1.0, r)), outer_bias);
	float lines = mix(1.0, pow(texture(noise, vec2(UV.y * 6.0, 0.37)).r, 1.6) * 1.6, line_contrast);
	float shape = (trail * lines + lead * 0.5) * across;
	ALBEDO = color.rgb * intensity * (trail * lines + lead);
	float ends = half_angle > 3.14 ? 1.0 : smoothstep(0.0, 0.3, half_angle - abs(angle));
	ALPHA = clamp(shape, 0.0, 1.0) * (1.0 - fade) * ends;
}
