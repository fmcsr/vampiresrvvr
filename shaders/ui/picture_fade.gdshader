shader_type canvas_item;
// A card's picture that runs out toward its foot in ragged smoke.

uniform sampler2D strokes : repeat_enable, filter_linear_mipmap;
// How far down it starts to run out (0 to 1).
uniform float from = 0.60;

void fragment() {
	float ragged = texture(strokes, vec2(UV.x * 0.42, UV.y * 1.30)).r - 0.5;
	COLOR.a *= 1.0 - smoothstep(from, 0.97, UV.y + ragged * 0.24);
}
