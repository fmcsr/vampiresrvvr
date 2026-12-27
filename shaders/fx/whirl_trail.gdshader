shader_type spatial;
// The ring of fire or ghost light that a blade on a chain or a thrown axe tears through the air (SweepTrail builds it
// along the way the blade has gone): UV = (how long ago the blade was there, 0 now .. 1 burnt out; how far out, 1 at the blade's point),
// UV2 = (how far round, in turns, so what burns hangs in the air where it was lit; how much of it is there, less
// where it has come loose from the blade). The blade draws a white-hot line that thins out and breaks up behind it;
// inside it fine red lines run on along the way and wane to a crescent, and flames lick in and out from it as they
// burn down. The chain leaves a faint smear behind it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(1.0, 0.16, 0.04, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.55, 0.22, 1.0);
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float intensity = 1.0;
// Where the line is (share of the way out), and where the trail begins and ends.
const float LINE = 0.95;
const float INNER = 0.28;
const float OUTER = 1.14;

void fragment() {
	float age = UV.x;
	float left = 1.0 - age;
	float out_at = UV.y;
	float around = UV2.x;
	float coarse = texture(noise, vec2(out_at * 1.5 + seed, around + seed * 2.7)).r;
	float fine = texture(noise, vec2(out_at * 6.5 + seed * 1.3, around * 2.0 + seed)).r;
	float lines = smoothstep(0.35, 0.95, coarse * 0.5 + fine * 0.6);
	// The crescent inside the blade's way.
	float inner = mix(INNER + 0.06, LINE * 0.98, pow(age, 0.42));
	float crescent = smoothstep(inner, mix(inner, LINE, 0.8) + 0.015, out_at) * (1.0 - smoothstep(LINE - 0.008, LINE + 0.015, out_at));
	float streaks = crescent * (0.08 + 0.92 * lines) * pow(left, 1.7);
	// The blade's own line, close behind it: a comet's head and a tail that breaks up.
	float torn = texture(noise, vec2(seed + 0.71, around * 3.0 + seed)).r;
	float wobble = (texture(noise, vec2(around * 4.0, seed + 0.2)).r - 0.5) * 0.03 * smoothstep(0.1, 0.8, age);
	float line = exp(-pow((out_at - LINE - wobble) / mix(0.006, 0.021, left * left), 2.0)) * pow(left, 2.6)
			* smoothstep(0.30, 0.62, torn + left * 0.42) * smoothstep(0.004, 0.035, age);
	// Flames: they stand on the line, spread as they burn and go out in tatters.
	float lick = texture(noise, vec2(around * 6.0 + seed, out_at * 1.7 - TIME * 0.55)).r * 0.55
			+ texture(noise, vec2(around * 15.0, out_at * 3.7 - TIME * 1.1 + seed)).r * 0.5;
	float spread = mix(0.03, 0.17, pow(age, 0.5));
	float off = out_at - LINE;
	float bed = 1.0 - smoothstep(0.0, spread * (off > 0.0 ? 0.85 : 1.0), abs(off));
	float burning = 0.36 + 0.34 * age;
	float flame = smoothstep(burning, burning + 0.2, lick * 0.58 + bed * 0.34) * smoothstep(0.0, 0.35, bed) * smoothstep(0.0, 0.06, age);
	// The chain's smear, close behind it.
	float smear = exp(-age * 22.0) * smoothstep(INNER, INNER + 0.3, out_at) * (1.0 - smoothstep(LINE - 0.05, LINE, out_at)) * (0.35 + 0.65 * fine);
	float hot = clamp(line * 1.1 + flame * (0.2 + 0.5 * bed) * left, 0.0, 1.0);
	float all = streaks * 0.5 + line + flame * mix(0.85, 0.55, age) + smear * 0.4;
	ALBEDO = mix(color.rgb, edge_color.rgb, hot) * intensity * (1.0 + line * 0.7);
	ALPHA = clamp(all, 0.0, 1.0) * (1.0 - fade) * smoothstep(0.0, 0.1, left) * (1.0 - smoothstep(OUTER - 0.03, OUTER, out_at)) * UV2.y;
}
