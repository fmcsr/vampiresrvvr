shader_type spatial;
// A chain of real iron links (a MultiMesh of tori, one instance a link) laid by the shader along the way
// from `start` to `end` (world space): each link turned a quarter from the last, dark, worn iron with ghost
// light running along it. reach (0..1) throws it out from the start; while it flies it whips (sway m), then
// it goes taut. As `fade` goes from 0 to 1 the links go out one by one from the far end.
render_mode blend_mix, depth_draw_opaque, cull_back, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 start = vec3(0.0);
uniform vec3 end = vec3(0.0, 0.0, -1.0);
uniform float reach = 1.0;
uniform float fade = 0.0;
// How far short of where it reaches the last link hangs (m): the hook's own length.
uniform float stop = 0.0;
// Distance between links (m), and a link's size.
uniform float link = 0.25;
uniform float size = 0.2;
uniform float sway = 0.0;
uniform float seed = 0.0;
uniform vec4 iron_color : source_color = vec4(0.36, 0.35, 0.34, 1.0);
uniform vec4 color : source_color = vec4(0.4, 0.95, 0.75, 1.0);
uniform float intensity = 1.0;

varying float v_along;
varying vec3 v_local;

vec3 way(float at, float whole, vec3 along, vec3 side) {
	float t = clamp(at / whole, 0.0, 1.0);
	float whip = sin(at * 2.1 - TIME * 38.0 + seed * 9.0) * sway * sin(t * 3.1416);
	float sag = -0.22 * sway * sin(t * 3.1416) - 0.05 * sin(t * 3.1416);
	return start + along * at + side * whip + vec3(0.0, sag + abs(whip) * 0.25, 0.0);
}

void vertex() {
	vec3 axis = end - start;
	float whole = max(length(axis), 0.001);
	vec3 along = axis / whole;
	vec3 side = normalize(cross(along, vec3(0.0, 1.0, 0.0)) + vec3(0.0001));
	float at = (float(INSTANCE_ID) + 0.5) * link;
	v_along = at;
	v_local = VERTEX;
	float shown = step(at, whole * reach - stop) * (1.0 - smoothstep(0.0, 0.12, fade * 1.12 - (1.0 - at / whole)));
	vec3 here = way(at, whole, along, side);
	vec3 next = way(at + 0.05, whole + 0.1, along, side);
	vec3 y = normalize(next - here);
	vec3 x = normalize(cross(y, vec3(0.0, 1.0, 0.0)) + vec3(0.0001));
	vec3 z = cross(x, y);
	// Every other link is turned a quarter, and all lean a little their own way.
	float turn = mod(float(INSTANCE_ID), 2.0) * 1.5708 + 0.5 * sin(float(INSTANCE_ID) * 2.3 + seed) + 0.6;
	mat3 basis = mat3(x * cos(turn) + z * sin(turn), y, z * cos(turn) - x * sin(turn));
	// The torus lies in x and z about y: stand it up along the chain and stretch it into an oval.
	vec3 p = vec3(VERTEX.x * 0.62, VERTEX.z, VERTEX.y);
	vec3 n = normalize(vec3(NORMAL.x / 0.62, NORMAL.z, NORMAL.y));
	vec3 placed = here + basis * (p * size) * shown;
	VERTEX = (VIEW_MATRIX * vec4(placed, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(basis * n, 0.0)).xyz);
}

void fragment() {
	float n = texture(noise, v_local.xz * 1.1 + v_along * 0.37).r;
	ALBEDO = iron_color.rgb * (0.5 + 0.9 * n);
	METALLIC = 0.4;
	ROUGHNESS = 0.42 + 0.35 * n;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float runs = smoothstep(0.55, 1.0, sin(v_along * 1.3 - TIME * 17.0 + seed));
	EMISSION = color.rgb * intensity * (edge * (0.02 + 0.95 * runs) + 0.14 * runs * n) + vec3(0.5, 0.56, 0.54) * edge * 0.06;
}
