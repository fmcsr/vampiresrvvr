shader_type spatial;
// Where the Piercing Arrow will fly (PiercingArrowFx), while the string is drawn: a thread of gold light over the ground, faint
// where it starts, with glints running out along it, a point where the arrow ends, and as the shot grows stronger
// (charge 0..1) a veil as wide as the arrow's path. On a quad (FxShapes' strip) laid flat from start to end (world space).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 start = vec3(0.0);
uniform vec3 end = vec3(0.0, 0.0, -1.0);
// Half the width of the arrow's path (m).
uniform float half_width = 0.55;
uniform float charge = 0.0;
uniform float shown = 1.0;
uniform vec4 color : source_color = vec4(1.0, 0.7, 0.26, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.93, 0.72, 1.0);

const float MARGIN = 0.25;
varying float v_length;

void vertex() {
	vec3 axis = end - start;
	float span = max(length(axis), 0.001);
	vec3 along = axis / span;
	vec3 across = normalize(cross(along, vec3(0.0, 1.0, 0.0)));
	v_length = span + MARGIN;
	vec3 world = start + along * (VERTEX.y + 0.5) * v_length + across * VERTEX.x * 2.0 * (half_width + MARGIN);
	world.y = ground_height(world.xz) + max(start.y - ground_height(start.xz), 0.03);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float at = (1.0 - UV.y) * v_length;
	float x = (UV.x * 2.0 - 1.0) * (half_width + MARGIN);
	float left = v_length - MARGIN - at;
	float begun = smoothstep(0.0, 3.0, at);
	float grain = texture(noise, vec2(x * 0.6, at * 0.16 - TIME * 0.35)).r;
	// The thread, and the glints that run along it.
	float thread = exp(-pow(x / 0.022, 2.0)) + 0.35 * exp(-pow(x / 0.075, 2.0));
	float run = pow(0.5 + 0.5 * cos(at * 1.9 - TIME * (5.0 + 5.0 * charge)), 14.0);
	float line = thread * begun * step(0.42, left) * (0.32 + 0.4 * charge + run * (0.7 + 0.9 * charge));
	// The point it ends in: a slim lozenge.
	float tip = abs(x) / 0.13 + abs(left - 0.21) / 0.24;
	float point = (1.0 - smoothstep(0.86, 1.0, tip)) * (0.35 + 0.65 * smoothstep(0.55, 0.86, tip));
	// The veil: how wide it strikes, brightest at its edges.
	float inside = abs(x) / half_width;
	float veil = (0.25 + 0.75 * smoothstep(0.55, 0.95, inside)) * (1.0 - smoothstep(0.95, 1.12, inside)) * smoothstep(0.3, 0.75, grain)
			* begun * smoothstep(0.0, 0.5, left) * charge;
	vec3 light = mix(color.rgb, core_color.rgb, clamp(run * thread, 0.0, 1.0)) * line * 1.1 + core_color.rgb * point * (0.6 + 0.9 * charge) + color.rgb * veil * 0.3;
	ALBEDO = light * shown;
	ALPHA = 1.0;
}
