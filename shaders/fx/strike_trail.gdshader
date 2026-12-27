shader_type spatial;
// The trail of a strike: a ribbon along the path of the blade (StrikeTrail; UV.x runs along the path,
// even in time, UV.y from its inner edge to the reach of the blow). head is where the blade is on it
// now. The blade's tip (tip, 0..1 across) draws a hard thin line of light; inside it hangs a crescent of
// fine steel lines, widest at the blade and burning away behind it; past it runs only the wind of the
// blow, with a faint line where its reach ends (COLOR.a: how far out the ribbon is drawn there). COLOR.r
// takes the light away where the blade isn't ahead of him.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float head = 0.0;
// How much of the path the trail covers behind the blade.
uniform float tail = 0.7;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float tip = 0.62;
uniform vec4 color : source_color = vec4(0.42, 0.56, 0.86, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform float intensity = 1.0;
// How thick the tip's line is; how much hangs inside it and from how far out; in fine lines (0) or rough shreds
// (1); how strong the wind past it is.
uniform float line = 1.0;
uniform float body = 1.0;
uniform float inner = 0.06;
uniform float torn = 0.0;
uniform float wind = 1.0;

void fragment() {
	float behind = (head - UV.x) / tail;
	float age = clamp(behind, 0.0, 1.0);
	float left = 1.0 - age;
	float on = smoothstep(0.0, 0.025, behind);
	float across = UV.y;
	// Lines drawn out along the path, finer toward the tip.
	float coarse = texture(noise, vec2(across * 2.1 + seed, UV.x * 0.12 + seed * 2.7)).r;
	float fine = texture(noise, vec2(across * 9.0 + seed * 1.3, UV.x * 0.2 + seed)).r;
	float lines = smoothstep(0.35, 0.95, coarse * 0.5 + fine * 0.6);
	// Shreds tear out of it from behind.
	float rough = texture(noise, vec2(across * 1.3 + seed * 1.9, UV.x * 0.55 + seed)).r * 0.6 + coarse * 0.4;
	lines = mix(lines, smoothstep(0.30 + age * 0.35, 0.42 + age * 0.35, rough), torn);
	// The crescent: its inner edge closes on the tip's line behind the blade.
	float closing = mix(inner, tip * 0.96, pow(age, 0.55));
	float crescent = smoothstep(closing, mix(closing, tip, 0.75) + 0.02, across) * (1.0 - smoothstep(tip - 0.01, tip + 0.02, across));
	float steel = crescent * (0.16 * (1.0 - torn) + 0.84 * lines) * left * left * body;
	float width = mix(0.012, 0.035, left) * line * mix(1.0, 0.4 + 0.9 * rough, torn);
	float rim = exp(-pow((across - tip) / width, 2.0)) * pow(left, 1.4);
	float out_there = clamp((across - tip) / (1.0 - tip), 0.0, 1.0);
	float drawn = COLOR.a * COLOR.a;
	float gust = step(tip, across) * lines * (1.0 - smoothstep(0.0, 1.0, out_there)) * 0.34 * left * left * drawn * wind;
	float limit = exp(-pow((out_there - 0.9) / 0.06, 2.0)) * 0.13 * left * step(tip, across) * drawn * wind;
	float glint = exp(-behind * 30.0) * smoothstep(0.0, tip, across) * (1.0 - smoothstep(tip, tip + 0.03, across));
	float start = smoothstep(0.0, 0.12, UV.x);
	float light = steel * 0.55 + rim * 0.95 + gust + limit + glint * 0.55;
	ALBEDO = mix(color.rgb, edge_color.rgb, clamp(rim + glint * 0.6 + left * left * 0.15, 0.0, 1.0)) * intensity * (1.0 + rim * 0.9);
	ALPHA = clamp(light, 0.0, 1.0) * on * start * (1.0 - fade) * COLOR.r;
}
