shader_type canvas_item;
// Darkens the camp behind the menu for what's written on it, and toward its corners, so the eye stays in the middle.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float dark_edges = 0.5;
// How dark it is at its left, its right, its foot and all over.
uniform vec4 veil = vec4(0.0);

void fragment() {
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float corner = length((SCREEN_UV - 0.5) * vec2(1.05, 1.0)) * 1.42;
	float clear = 1.0 - dark_edges * smoothstep(0.45, 1.05, corner);
	clear *= (1.0 - veil.x * smoothstep(0.42, 0.05, SCREEN_UV.x)) * (1.0 - veil.y * smoothstep(0.70, 0.97, SCREEN_UV.x));
	clear *= (1.0 - veil.z * smoothstep(0.70, 0.97, SCREEN_UV.y)) * (1.0 - 0.6 * smoothstep(0.16, 0.0, SCREEN_UV.y));
	COLOR = vec4(seen * clear * (1.0 - veil.w), 1.0);
}
