// Shared by the marks the powers leave on the ground (scorch, cracks, frost_ground, storm_burn, dark_trail):
// they lie flat a finger's width above the floor, but are lit like it, with relief of their own.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;

// Fine grain that doesn't show how its texture repeats: two turned copies whose sizes never line up.
float grain(vec2 at, float scale) {
	float a = texture(noise, at * scale).r;
	float b = texture(noise, vec2(at.x * 0.79 - at.y * 0.61, at.x * 0.61 + at.y * 0.79) * scale * 0.73 + 0.37).r;
	return clamp((a + b - 1.0) * 0.68 + 0.5, 0.0, 1.0);
}

// The normal (view space) of a surface at view position `at` with normal n once it is raised by height (m).
vec3 raised(vec3 at, vec3 n, float height) {
	vec3 across = dFdx(at);
	vec3 down = dFdy(at);
	vec3 r1 = cross(down, n);
	vec3 r2 = cross(n, across);
	float area = dot(across, r1);
	vec3 slope = sign(area) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(area) * n - slope);
}

// What glowing things look like as they cool: heat 1 is yellow-orange, 0.5 orange-red, 0 a last dull red.
vec3 embers_at(float heat, vec3 hot, vec3 cold) {
	return mix(cold * 0.35, mix(cold, hot, smoothstep(0.25, 0.8, heat)), smoothstep(0.0, 0.35, heat)) * (0.15 + 3.0 * heat * heat);
}

// Fractures around a blow at the center, in the way real ones run: long pieces between lines out from it, broken
// across here and there. 0 on a fracture, rising toward the middle of a piece. around: how many times the
// pattern repeats round the circle (each has about 8 pieces).
float fracture(vec2 at, float seed, float around) {
	float r = max(length(at), 0.05);
	vec2 bent = at + (vec2(texture(noise, at * 0.16 + seed).r, texture(noise, at * 0.16 + seed + 0.47).r) - 0.5) * (0.5 + 0.35 * r);
	float angle = atan(bent.x, -bent.y);
	// At its finest: where the angle wraps round, the texture would otherwise be read at its coarsest.
	return textureLod(cells, vec2(angle / 6.2831853 * around + seed, log(max(length(bent), 0.08)) * 0.3 * around + seed * 1.7), 0.0).r;
}
