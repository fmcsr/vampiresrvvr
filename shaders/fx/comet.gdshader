shader_type spatial;
// The flames a meteor drags behind it (MeteorRainFx): a ribbon from its head (end, world space) back to `start` that turns
// about its length to face the camera. They hug the rock, white-hot, stream back in torn tongues, redden and part, and
// run out in a ragged point.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 start = vec3(0.0);
uniform vec3 end = vec3(0.0, 0.0, -1.0);
// Half the width of the flames at the head (m), and how long they get (m).
uniform float wide = 0.4;
uniform float reach = 4.0;
uniform float rush = 22.0;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.8, 0.42, 1.0);
uniform vec4 color : source_color = vec4(1.0, 0.42, 0.09, 1.0);
uniform vec4 cool_color : source_color = vec4(0.62, 0.08, 0.015, 1.0);

const float ROOM = 1.7;
varying float v_length;

void vertex() {
	vec3 axis = end - start;
	v_length = max(length(axis), 0.001);
	vec3 along = axis / v_length;
	vec3 middle = (start + end) * 0.5;
	vec3 across = normalize(cross(along, normalize(INV_VIEW_MATRIX[3].xyz - middle)));
	// (Past the head by its own width: the flames close round the front of the rock.)
	float long = v_length + wide;
	vec3 world = start + along * (VERTEX.y + 0.5) * long + across * VERTEX.x * 2.0 * wide * ROOM;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// How far behind the rock's middle (m; below 0 ahead of it), and how far out (1: the flames' edge at the head).
	float back = UV.y * (v_length + wide) - wide;
	float out_to = (UV.x * 2.0 - 1.0) * ROOM;
	float share = clamp(back / reach, 0.0, 1.0);
	float drift = texture(noise, vec2(seed, back * 0.16 - TIME * rush * 0.1)).r - 0.5;
	out_to += drift * 2.2 * share;
	float big = texture(noise, vec2(out_to * 0.14 + seed, back * 0.13 - TIME * rush * 0.13)).r;
	float fine = texture(noise, vec2(out_to * 0.34 + seed * 2.0, back * 0.3 - TIME * rush * 0.3)).r;
	float tongues = (big - 0.5) * 1.6 + (fine - 0.5) * 1.1;
	float round_front = length(vec2(out_to, min(back / wide, 0.0)));
	float body = 1.0 - round_front / mix(1.0, 0.42, share) + tongues * (0.25 + 1.1 * share) - share * share * 0.9;
	float flame = smoothstep(0.0, 0.3, body);
	float heat = clamp(body * 1.25 - share * 0.75, 0.0, 1.0);
	vec3 light = mix(cool_color.rgb, color.rgb, smoothstep(0.02, 0.4, heat));
	light = mix(light, hot_color.rgb, smoothstep(0.45, 0.95, heat));
	float shown = flame * (1.0 - fade) * smoothstep(1.0, 0.75, share);
	ALBEDO = light * (0.5 + 1.25 * heat) * shown;
	// Its far, cooler end is smoke as much as fire: it covers what's behind it a little.
	ALPHA = shown * 0.4 * smoothstep(0.0, 0.5, share);
}
