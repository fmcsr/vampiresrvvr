shader_type spatial;
// Verdict's wave of light, running out over the ground on a flat disc (Fx.flat_mesh). front (m) is where it has
// got to: a hard thin line of light that runs ahead here and lags behind there, with needles of light standing in
// it and drawn out behind it, and a fainter second line following. It goes out with `fade`.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float front = 0.0;
// How far back the needles reach (m).
uniform float tail = 1.5;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float intensity = 1.0;
uniform vec4 color : source_color = vec4(0.36, 0.58, 1.0, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
}

void fragment() {
	float r = length(local);
	vec2 way = r > 0.001 ? local / r : vec2(0.0, -1.0);
	float turn = atan(way.x, -way.y) / 6.2831853;
	// (At its finest: where the angle wraps round, the texture would otherwise be read at its coarsest.)
	float broad = textureLod(noise, vec2(turn * 5.0 + seed, seed * 2.7), 0.0).r;
	float needle = textureLod(noise, vec2(turn * 31.0 + seed, r * 0.035 + seed * 1.3), 0.0).r;
	float thread = textureLod(noise, vec2(turn * 83.0 - seed, r * 0.05 + seed), 0.0).r;
	float behind = front * (1.0 + (broad - 0.5) * 0.06) - r;
	float on = smoothstep(-0.02, 0.03, behind);
	// Each needle has a length of its own.
	float standing = smoothstep(0.42, 0.72, needle * 0.65 + thread * 0.4);
	float length_of = tail * (0.25 + 1.0 * standing);
	float back = clamp(behind / length_of, 0.0, 1.0);
	float needles = on * standing * pow(1.0 - back, 1.8);
	float line = exp(-pow(behind / 0.04, 2.0)) * (0.35 + 0.7 * broad);
	float second = exp(-pow((behind - 0.42) / 0.035, 2.0)) * 0.35 * smoothstep(0.45, 0.6, thread * 0.5 + broad * 0.5);
	float veil = on * pow(clamp(1.0 - behind / tail, 0.0, 1.0), 3.0) * 0.16;
	float light = line + needles * 0.75 + second + veil;
	ALBEDO = mix(color.rgb, edge_color.rgb, clamp(line * 0.9 + needles * needles * 0.7, 0.0, 1.0)) * intensity * (1.0 + line * 0.7);
	ALPHA = clamp(light, 0.0, 1.0) * (1.0 - fade) * smoothstep(0.15, 0.6, r);
}
