shader_type spatial;
// Scorched ground on a flat slice or disc that opens toward -Z (Fx.flat_mesh): mud burned black where the
// fire has passed (out to `front`, m, and in to `hollow`), ash lying on it in drifts, its edge eaten into tongues that point the
// way the fire blew. Coals glow in it: as `heat` falls from 1 to 0 the glowing patches shrink to veins, then
// to single specks, cooling from hot to cold color. Then the whole mark fades out with `fade`.
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "on_ground.gdshaderinc"
#include "ground_mark.gdshaderinc"

uniform float half_angle = 0.7;
uniform float front = 0.0;
// Above 0, only a ring has burned: inside this (m) the ground is as it was.
uniform float hollow = 0.0;
uniform float heat = 1.0;
uniform float fade = 0.0;
uniform vec4 char_color : source_color = vec4(0.05, 0.036, 0.026, 1.0);
uniform vec4 soot_color : source_color = vec4(0.2, 0.165, 0.135, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.47, 0.1, 1.0);
uniform vec4 cold_color : source_color = vec4(0.62, 0.05, 0.0, 1.0);
// How dark the char is (0..1) and how many coals glow in it.
uniform float char_strength = 1.0;
uniform float ember_amount = 1.0;

varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float r = length(local);
	float angle = atan(local.x, -local.y);
	float to_side = half_angle > 3.14 ? 99.0 : (half_angle - abs(angle)) * r;
	float n = texture(noise, world * 0.33).r;
	float fine = grain(world + 0.4, 1.15);
	float broad = texture(noise, world * 0.08 + 0.3).r;
	// Tongues: the edge reaches out along lines from the center.
	vec2 out_dir = r > 0.001 ? local / r : vec2(0.0, -1.0);
	float tongue = texture(noise, out_dir * 0.85 + vec2(r * 0.035, 0.17)).r;
	float ragged = ((tongue - 0.5) * 2.6 + (broad - 0.5) * 1.2 + (n - 0.5) * 0.9) * (hollow > 0.0 ? 0.4 : 1.0);
	float burned = smoothstep(-0.3, 1.1, front - r + ragged) * smoothstep(-0.3, 1.0, to_side + (n - 0.5) * 1.6 + (broad - 0.5) * 1.2)
			* smoothstep(0.25, 1.1, r - hollow + (n - 0.5) * 0.8);
	// Char, crumbled and dull, with ash drifted over parts of it.
	float ash = smoothstep(0.52, 0.72, n * 0.55 + fine * 0.45) * smoothstep(0.35, 0.65, broad + 0.1);
	vec3 color = mix(char_color.rgb * (0.55 + 0.9 * fine), soot_color.rgb * (0.6 + 0.5 * fine), ash * 0.55);
	// Coals: hottest along broken ridges of the noise and in small clumps.
	float ridge = 1.0 - abs(texture(noise, world * 0.42 + 0.11).r * 2.0 - 1.0) * 2.2;
	float clump = texture(noise, world * 0.95 + 0.7).r;
	float hold = pow(heat, 0.6);
	float warmth = ridge * 0.42 + clump * 0.62 + (broad - 0.5) * 0.5;
	float glowing = smoothstep(0.0, 0.16, warmth - mix(1.02, 0.58, hold)) * burned * ember_amount;
	float breathing = 0.8 + 0.2 * sin(TIME * 3.1 + clump * 23.0);
	float hot = clamp((warmth - mix(1.02, 0.58, hold)) * 2.6 + 0.15, 0.0, 1.0) * mix(0.5, 1.0, hold);
	EMISSION = embers_at(hot, hot_color.rgb, cold_color.rgb) * glowing * breathing * (1.0 - fade);
	ALBEDO = mix(color, vec3(0.0), glowing * 0.8);
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
	NORMAL = raised(VERTEX, FRONT_FACING ? NORMAL : -NORMAL, (fine * 0.05 + n * 0.09) * burned);
	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, n * 0.6 + fine * 0.4);
	ALPHA = clamp(burned * (0.72 + 0.26 * n) * char_strength, 0.0, 1.0) * gone * (1.0 - smoothstep(0.7, 1.0, fade));
	// Most of the disc is bare: skipping it here saves lighting it.
	if (ALPHA < 0.012) {
		discard;
	}
}
