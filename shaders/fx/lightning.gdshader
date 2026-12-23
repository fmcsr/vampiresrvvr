shader_type spatial;
// A bolt of lightning from `top` to `bottom` (world space) on PowerFx's bolt mesh: a jagged trunk with
// branches that fork off it and die out, each a ribbon that turns to face the camera, white-hot in the
// middle with a colored glow about it. A new `seed` gives it a new path. The mesh's UV = (across 0..1, along
// its own branch 0..1) and UV2 = (which branch, 0 the trunk; where on the trunk it forks off).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 top = vec3(0.0, 20.0, 0.0);
uniform vec3 bottom = vec3(0.0);
uniform float seed = 0.0;
// Width of the glow (m; the core is a fifth of it), and how far the path strays (m).
uniform float width = 1.4;
uniform float stray = 1.6;
uniform float fade = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.72, 0.36, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float intensity = 2.2;

varying float v_thin;

float hash(float x) {
	return fract(sin(x * 127.1) * 43758.5453) * 2.0 - 1.0;
}

// A jagged line: straight pieces between random points.
float zig(float x, float s) {
	float k = floor(x);
	return mix(hash(k + s * 17.0), hash(k + 1.0 + s * 17.0), fract(x));
}

vec2 strays(float t, float s) {
	return vec2(zig(t * 4.0, s) + 0.42 * zig(t * 11.0, s + 1.7) + 0.17 * zig(t * 29.0, s + 5.1),
			zig(t * 4.0, s + 9.3) + 0.42 * zig(t * 11.0, s + 3.9) + 0.17 * zig(t * 29.0, s + 7.7));
}

// x and z are two directions across the bolt.
vec3 trunk(float t, vec3 x, vec3 z) {
	vec2 off = strays(t, seed) * stray * smoothstep(0.0, 0.25, 1.0 - t);
	return mix(top, bottom, t) + x * off.x + z * off.y;
}

vec3 path(float branch, float fork, float t, vec3 x, vec3 z) {
	if (branch < 0.5) {
		return trunk(t, x, z);
	}
	float s = seed + branch * 3.1;
	vec3 down = bottom - top;
	float reach = length(down) * (0.16 + 0.12 * hash(s)) * (0.5 + 0.8 * (1.0 - fork));
	vec3 way = normalize(normalize(down) * (0.75 + 0.35 * hash(s + 2.0)) + x * hash(s + 4.0) * 1.1 + z * hash(s + 6.0) * 1.1);
	vec2 off = strays(t * 0.6, s) * stray * 0.55 * t;
	return trunk(fork, x, z) + way * reach * t + x * off.x + z * off.y;
}

void vertex() {
	vec3 down = normalize(bottom - top);
	vec3 x = normalize(cross(down, abs(down.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
	vec3 z = cross(x, down);
	float t = UV.y;
	vec3 at = path(UV2.x, UV2.y, t, x, z);
	vec3 along = path(UV2.x, UV2.y, min(t + 0.02, 1.0), x, z) - path(UV2.x, UV2.y, max(t - 0.02, 0.0), x, z);
	vec3 to_camera = normalize(INV_VIEW_MATRIX[3].xyz - at);
	vec3 side = normalize(cross(along, to_camera) + vec3(0.0001));
	v_thin = UV2.x < 0.5 ? 1.0 : 0.5 * (1.0 - t * 0.85);
	at += side * (UV.x - 0.5) * width * v_thin;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.1, 0.26, x);
	float glow = pow(1.0 - x, 3.2);
	ALBEDO = (core_color.rgb * core * 1.6 + color.rgb * glow * 0.7) * intensity;
	ALPHA = clamp(core + glow, 0.0, 1.0) * (1.0 - fade) * mix(0.55, 1.0, v_thin);
}
