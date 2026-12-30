shader_type spatial;
// What something swift leaves in the air: a ribbon from `start` to `end` (world space) on a quad that turns
// about its length to face the camera (or lies flat on the ground with `flat`), torn into streaks along it. head (0..1) is how
// far along it has got; behind it the ribbon frays and thins, eaten from its start as tail goes 0 to 1. It
// is a dark body (body, 0 for none: pure light) with light in its core. Premultiplied, so one ribbon can
// both darken and shine.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 start = vec3(0.0);
uniform vec3 end = vec3(0.0, 0.0, -1.0);
uniform float width = 0.6;
uniform float head = 1.0;
uniform float tail = 0.0;
uniform float fade = 0.0;
uniform float flat_on_ground = 0.0;
uniform vec4 color : source_color = vec4(0.7, 0.95, 0.85, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float intensity = 1.6;
// Share of the width the bright core takes.
uniform float core = 0.12;
uniform vec4 body_color : source_color = vec4(0.01, 0.006, 0.02, 1.0);
uniform float body = 0.0;
// How fast the streaks run along it (m/s) and how torn it is (0..1).
uniform float rush = 6.0;
uniform float torn = 0.8;
// How much it narrows toward both its ends (a slash).
uniform float taper = 0.0;
// How far its line wanders like smoke as it ages (in half widths), and how much wider than the ribbon its
// quad is, to have the room for it.
uniform float curl = 0.0;
uniform float room = 1.0;
uniform float seed = 0.0;

varying float v_length;

void vertex() {
	vec3 axis = end - start;
	v_length = max(length(axis), 0.001);
	vec3 along = axis / v_length;
	vec3 middle = (start + end) * 0.5;
	vec3 to_camera = normalize(INV_VIEW_MATRIX[3].xyz - middle);
	vec3 across = cross(along, mix(to_camera, vec3(0.0, 1.0, 0.0), flat_on_ground));
	across = length(across) > 0.001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
	vec3 world = middle + across * VERTEX.x * width * room + along * VERTEX.y * v_length;
	if (flat_on_ground > 0.5) {
		world.y = ground_height(world.xz) + max(start.y - ground_height(start.xz), 0.03);
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float t = 1.0 - UV.y;
	float at = t * v_length;
	float x = (UV.x * 2.0 - 1.0) * room;
	float behind = clamp((head - t) / max(head, 0.001), 0.0, 1.0);
	x += (texture(noise, vec2(at * 0.04 + seed, TIME * 0.1 + seed)).r - 0.5) * 2.0 * curl * (0.35 + 0.65 * behind);
	float streaks = texture(noise, vec2(x * 0.42 + seed, at * 0.045 + TIME * rush * 0.045)).r;
	float fine = texture(noise, vec2(x * 1.1 + seed * 2.0, at * 0.12 + TIME * rush * 0.12)).r;
	// The ribbon spreads and frays behind the head.
	float spread = mix(0.35, 1.0, smoothstep(0.0, 0.5, behind));
	spread = mix(spread, max(sin(t * 3.1416), 0.02), taper);
	x /= mix(1.0, max(sin(t * 3.1416), 0.02), taper);
	float edge = 1.0 - smoothstep(0.25, 1.0, abs(x) / spread + (streaks - 0.5) * 1.1 * torn);
	float left = smoothstep(tail * 1.3 - 0.3, tail * 1.3, t * 0.55 + streaks * 0.5);
	float shown = step(t, head) * smoothstep(0.0, 0.5, at) * edge * left * (1.0 - fade);
	float strands = mix(1.0, smoothstep(0.35, 0.75, streaks * 0.6 + fine * 0.5), torn);
	float hot = (1.0 - smoothstep(core * 0.4, core, abs(x + (streaks - 0.5) * 0.5 * core))) * (1.0 - 0.6 * behind);
	vec3 light = (color.rgb * strands * (0.25 + 0.75 * (1.0 - behind)) + core_color.rgb * hot * 2.0) * intensity * shown;
	float dark = shown * body * smoothstep(0.2, 0.6, streaks * 0.6 + fine * 0.45 + 0.15);
	ALBEDO = light + body_color.rgb * dark;
	ALPHA = clamp(dark, 0.0, 1.0);
}
