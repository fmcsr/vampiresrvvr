shader_type spatial;
// A holy sigil on a flat disc (Fx.flat_mesh) of `radius` (m): two rings with rune marks between them,
// a six-pointed star, spokes and a core ring, in glowing gold that turns slowly and burns brighter as
// `charge` rises from 0 to 1 (the strike), then fades with `fade`. Additive, so it blooms.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform float radius = 7.5;
uniform float charge = 0.0;
uniform float fade = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.78, 0.38, 1.0);

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
}

float hash(float x) {
	return fract(sin(x * 91.3) * 43758.5453);
}

float line(float distance, float width) {
	float aa = fwidth(distance);
	return 1.0 - smoothstep(width - aa, width + aa, abs(distance));
}

// The outline of an equilateral triangle with circumradius 0.76, turned by `turn`.
float triangle(vec2 p, float turn) {
	float outline = 0.0;
	for (int k = 0; k < 3; k++) {
		float a = turn + float(k) * 2.0944;
		vec2 normal = vec2(sin(a), cos(a));
		float inside = 1.0;
		for (int j = 0; j < 3; j++) {
			float b = turn + float(j) * 2.0944;
			inside *= j == k ? 1.0 : step(dot(p, vec2(sin(b), cos(b))), 0.39);
		}
		outline = max(outline, line(dot(p, normal) - 0.38, 0.006) * inside);
	}
	return outline;
}

void fragment() {
	vec2 p = local / radius;
	float r = length(p);
	float spin = TIME * (0.25 + 0.6 * charge);
	float angle = atan(p.x, -p.y);
	float rings = max(line(r - 0.97, 0.008), max(line(r - 0.84, 0.006), line(r - 0.34, 0.006)));
	float a = angle + spin;
	float seg = a * 30.0 / 6.2832;
	float id = floor(seg);
	float in_seg = fract(seg);
	float rune_band = step(0.865, r) * step(r, 0.945);
	float level = (r - 0.865) / 0.08;
	float rune = rune_band * step(0.18, in_seg) * step(in_seg, 0.82) * max(line(in_seg - 0.5, 0.06 * step(0.4, hash(id))),
			line(level - mix(0.2, 0.8, hash(id + 7.0)), 0.07)) * step(0.25, hash(id + 3.0));
	vec2 q = vec2(cos(-spin * 0.6) * p.x - sin(-spin * 0.6) * p.y, sin(-spin * 0.6) * p.x + cos(-spin * 0.6) * p.y);
	float star = max(triangle(q, 0.0), triangle(q, 1.0472)) * step(r, 0.85);
	float spokes = line(sin((angle - spin * 0.4) * 6.0) * r, 0.01) * step(0.34, r) * step(r, 0.84) * 0.6;
	float marks = max(max(rings, rune), max(star, spokes));
	float inner_glow = (1.0 - smoothstep(0.0, 1.0, r)) * 0.18 * charge;
	float intensity = mix(0.5, 3.2, charge * charge);
	ALBEDO = color.rgb * intensity;
	ALPHA = clamp(marks + inner_glow, 0.0, 1.0) * smoothstep(0.0, 0.2, charge + 0.12) * (1.0 - fade) * step(r, 1.0);
}
