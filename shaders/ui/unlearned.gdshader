shader_type canvas_item;
// A power's picture in dim grey: it isn't learned yet.

void fragment() {
	float light = dot(COLOR.rgb, vec3(0.34, 0.52, 0.14));
	COLOR.rgb = mix(vec3(0.032, 0.031, 0.034), vec3(0.44, 0.42, 0.40), light);
}
