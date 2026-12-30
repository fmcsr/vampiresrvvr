// Lays flat marks over the ups and downs of the ground: over the edges of terraces, their stairs and the lava's banks.
// GameMap hands over the heights (GroundField.picture()); without a map the ground is flat.
global uniform sampler2D ground_heights : filter_linear, repeat_disable;
global uniform float ground_half_size;

float ground_height(vec2 at) {
	return ground_half_size > 0.0 ? textureLod(ground_heights, at / (2.0 * ground_half_size) + 0.5, 0.0).r : 0.0;
}

// A vertex of a flat mesh that lies on the ground, moved up or down to where the ground is under it. The mesh keeps
// how far it lies above the ground at its own middle, whichever of its axes points up.
vec3 laid(vec3 vertex, mat4 model) {
	vec3 at = (model * vec4(vertex, 1.0)).xyz;
	float over = max(model[3].y - ground_height(model[3].xz), 0.03);
	vec3 up = vec3(model[0].y / dot(model[0], model[0]), model[1].y / dot(model[1], model[1]), model[2].y / dot(model[2], model[2]));
	return vertex + up * (ground_height(at.xz) + over - model[3].y);
}
