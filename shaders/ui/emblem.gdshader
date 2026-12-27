shader_type canvas_item;
// What lies in a medallion of the ash tree. An emblem (art/blender/emblems.py): red is the metal as photographed, green
// what's raised, which its bough's light pours into once it's open. Or, with `pictured`, a power's picture cut round.

uniform bool pictured = false;
uniform vec3 light : source_color = vec3(1.0, 0.6, 0.3);
// How much of its light it has: 0 cold iron, 1 open.
uniform float lit : hint_range(0.0, 1.0) = 0.0;
// How bright it's seen.
uniform float seen = 1.0;

void fragment() {
	vec4 metal = texture(TEXTURE, UV);
	float away = length(UV - 0.5) * 2.0;
	float edge = fwidth(away);
	float inside = 1.0 - smoothstep(1.0 - edge * 1.5, 1.0, away);
	if (pictured) {
		vec3 cold = vec3(dot(metal.rgb, vec3(0.30, 0.55, 0.15))) * vec3(0.62, 0.64, 0.70) * 0.8;
		vec3 color = mix(cold, metal.rgb, lit);
		// Under the ring's shoulder it's dark.
		color *= 1.0 - 0.65 * smoothstep(0.68, 1.0, away);
		COLOR = vec4(color * seen, inside);
	} else {
		float gray = metal.r;
		vec3 iron = gray * vec3(1.0, 0.97, 0.94);
		vec3 warm = light * (0.10 + gray * 1.55) + vec3(pow(gray, 3.0));
		vec3 color = mix(iron, warm, metal.g * lit);
		// Its light lies on the disc round it.
		color += light * lit * 0.16 * (1.0 - metal.g) * (1.0 - away * away) * (0.4 + 2.0 * gray);
		COLOR = vec4(color * seen, metal.a * inside);
	}
}
