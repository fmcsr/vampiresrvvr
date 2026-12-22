shader_type canvas_item;
// A HUD orb's liquid seen through its glass ball: filled to `fill` from the bottom, its surface
// rippling and a bright line where it meets the air, a slow swirl of darker and lighter liquid
// inside, shaded as the inside of a sphere (dark toward the rim), the empty part dark glass. A
// shield (`shield`, a share like fill) shows as a pale light rising around the rim. A soft
// highlight up and to the left is the glass. Drawn on a square; everything outside the circle is
// clear.

uniform vec4 liquid_color : source_color = vec4(0.62, 0.04, 0.03, 1.0);
uniform vec4 deep_color : source_color = vec4(0.12, 0.0, 0.0, 1.0);
uniform vec4 shield_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float shield : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// A seed so two orbs don't swirl alike.
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float inside = 1.0 - smoothstep(0.985, 1.0, radius);
	// The sphere's depth here: 1 at the middle, 0 at the rim.
	float depth = sqrt(max(1.0 - radius * radius, 0.0));
	float t = TIME + seed * 17.0;

	// The surface: level with the fill (screen y grows down, so the liquid lies below it), rippling.
	float level = 1.0 - 2.0 * fill;
	float ripple = sin(p.x * 5.5 + t * 1.9) * 0.018 + sin(p.x * 11.0 - t * 2.7) * 0.009;
	float surface = level + ripple * (1.0 - abs(level));
	float wet = smoothstep(surface - 0.012, surface + 0.012, p.y);

	// The swirl: two layers of noise drifting different ways, bent around the middle.
	float angle = atan(p.y, p.x);
	vec2 swirl = vec2(angle * 0.16 + t * 0.012, radius * 0.55 - t * 0.03);
	float churn = texture(noise, swirl + vec2(seed, 0.0)).r * 0.6 + texture(noise, p * 0.45 + vec2(t * 0.02, -t * 0.035)).r * 0.4;
	vec3 liquid = mix(deep_color.rgb, liquid_color.rgb, smoothstep(0.28, 0.82, churn));
	liquid *= 0.35 + 0.85 * depth;
	// The surface line, brighter where the liquid meets the air.
	float line = (1.0 - smoothstep(0.0, 0.035, abs(p.y - surface))) * step(fill, 0.995) * step(0.005, fill);
	liquid += liquid_color.rgb * line * 0.9;

	vec3 empty = vec3(0.02, 0.017, 0.016) * (0.4 + 0.6 * depth);
	vec3 color = mix(empty, liquid, wet);

	// A shield: pale light rising around the rim, up to its share.
	float shield_rim = smoothstep(0.62, 1.0, radius) * step(1.0 - 2.0 * shield, p.y) * step(0.001, shield);
	color = mix(color, shield_color.rgb, shield_rim * (0.55 + 0.15 * sin(t * 3.0)));

	// The glass: a soft highlight up and to the left, a faint one down and to the right, a darker rim.
	vec2 glint = p - vec2(-0.34, -0.42);
	color += vec3(1.0, 0.96, 0.9) * (exp(-dot(glint, glint) * 10.0) * 0.32 + exp(-dot(glint, glint) * 60.0) * 0.25);
	vec2 bounce = p - vec2(0.38, 0.5);
	color += vec3(1.0, 0.9, 0.85) * exp(-dot(bounce, bounce) * 14.0) * 0.06;
	color *= 0.75 + 0.25 * smoothstep(0.0, 0.35, depth);
	COLOR = vec4(color, inside);
}
