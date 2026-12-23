// What a ghost's two passes share: which of it is left as it frays away (dissolve, 0..1).
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float dissolve = 0.0;

float left_of_it(vec2 uv) {
	return smoothstep(dissolve - 0.03, dissolve + 0.03, texture(noise, uv * 1.7 + 0.3).r * 0.9 + 0.05);
}
