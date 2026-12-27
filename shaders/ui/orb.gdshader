shader_type canvas_item;
// The liquid in a HUD vessel: filled to `fill` from the bottom, clouds of darker and lighter liquid turning slowly in it
// (the kit's liquid.png), lit from within near its top and dark where the glass bends away, its rippling top seen a little
// from above with a bright line where it meets the glass. A shield (`shield`, a share like fill) is a pale light rising along
// the glass. The glass itself, its shine and its dark rim, is part of the bar over it (art/blender/hud_bar.py). Drawn on a
// square; everything outside the circle is clear.

uniform vec4 liquid_color : source_color = vec4(0.62, 0.04, 0.03, 1.0);
uniform vec4 light_color : source_color = vec4(0.95, 0.3, 0.16, 1.0);
uniform vec4 deep_color : source_color = vec4(0.08, 0.0, 0.0, 1.0);
uniform vec4 shield_color : source_color = vec4(1.0, 0.93, 0.76, 1.0);
uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float shield : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D strokes : repeat_enable, filter_linear_mipmap;
// So two vessels don't turn alike.
uniform float seed = 0.0;

vec2 turned(vec2 p, float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float t = TIME + seed * 17.0;

	// How high it stands (screen y grows down), and its top: a flat ellipse as wide as the glass is there.
	float level = 1.0 - 2.0 * fill;
	level += (sin(p.x * 4.2 + t * 1.6) * 0.020 + sin(p.x * 9.0 - t * 2.3) * 0.009) * (1.0 - abs(level));
	float half_width = sqrt(max(1.0 - level * level, 0.0001));
	float bend = sqrt(max(1.0 - p.x * p.x / (half_width * half_width), 0.0)) * 0.13 * half_width;
	float wet = smoothstep(level - bend - 0.015, level - bend + 0.015, p.y);
	float top = wet * (1.0 - smoothstep(level + bend - 0.015, level + bend + 0.015, p.y)) * step(fill, 0.985);

	// Two layers of clouds turning against each other, bent as they would be in a round glass.
	vec2 round_p = p / (0.62 + 0.38 * sqrt(max(1.0 - radius * radius, 0.0)));
	float churn = texture(strokes, turned(round_p, t * 0.050) * 0.17 + vec2(seed, 0.3)).r;
	churn = churn * 0.6 + texture(strokes, turned(round_p, -t * 0.034) * 0.11 + vec2(0.7, seed + t * 0.004)).r * 0.4;
	float under = p.y - level;
	// It glows under its top and sinks into the dark toward the glass.
	float lit = exp(-max(under, 0.0) * 1.5) * (1.0 - 0.75 * smoothstep(0.35, 1.0, radius));
	vec3 color = mix(deep_color.rgb, liquid_color.rgb, clamp(0.25 + 0.95 * lit + 0.55 * (churn - 0.5), 0.0, 1.0));
	color += light_color.rgb * (0.30 * lit * smoothstep(0.35, 0.95, churn) + 0.10 * lit);
	// Its top: a paler film, a bright line along its nearer edge.
	vec3 film = mix(liquid_color.rgb, light_color.rgb, 0.30 + 0.30 * churn) * (0.75 + 0.35 * (1.0 - abs(p.x)));
	color = mix(color, film, top * 0.85);
	float brim = (1.0 - smoothstep(0.0, 0.028, abs(p.y - level - bend))) * step(fill, 0.985) * step(0.01, fill);
	color += light_color.rgb * brim * 0.55 * (1.0 - smoothstep(0.75, 0.98, radius));

	vec3 empty = vec3(0.022, 0.020, 0.022) + vec3(0.03, 0.026, 0.024) * smoothstep(1.0, 0.2, radius);
	color = mix(empty, color, wet);

	float rim = smoothstep(0.66, 0.97, radius) * step(1.0 - 2.0 * shield, p.y) * step(0.001, shield);
	color = mix(color, shield_color.rgb, rim * (0.62 + 0.12 * sin(t * 3.0)));
	COLOR = vec4(color, 1.0 - smoothstep(0.985, 1.0, radius));
}
