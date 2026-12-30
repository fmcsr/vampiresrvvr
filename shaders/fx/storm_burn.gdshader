shader_type spatial;
// Where lightning went to ground, on a flat disc (Fx.flat_mesh): the ground charred in the middle and
// figures burned out from it like the roots of a tree, thick limbs that split into ever finer ones, out to
// `front` (m). Light runs in them, gold as they are struck, and cools with `heat` from 1 to 0. charge
// (0..1) shows them gathering instead, light creeping inward from the rim. Then all of it fades (fade).
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "on_ground.gdshaderinc"
#include "ground_mark.gdshaderinc"

uniform float radius = 6.0;
uniform float front = 0.0;
uniform float charge = 0.0;
uniform float heat = 1.0;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.72, 0.34, 1.0);
uniform vec4 cold_color : source_color = vec4(0.55, 0.1, 0.02, 1.0);
uniform vec4 char_color : source_color = vec4(0.03, 0.026, 0.024, 1.0);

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
	float out_there = r / radius;
	float n = texture(noise, world * 0.35 + seed).r;
	float fine = grain(world + seed, 1.3);
	// Limbs, twigs off them, and threads off those: each finer set shows only near the one before. How near
	// their middles tells how hot they run.
	float limb = fracture(local, seed, 1.0);
	float twig = fracture(local * 1.15, seed + 0.37, 2.0);
	float thread = fracture(local * 1.3, seed + 0.71, 5.0);
	float thin = clamp(1.0 - out_there, 0.0, 1.0);
	float limbs = 1.0 - smoothstep(0.0, 0.05 + 0.08 * thin, limb);
	float twigs = (1.0 - smoothstep(0.0, 0.035 + 0.05 * thin, twig)) * (1.0 - smoothstep(0.08, 0.34, limb));
	float threads = (1.0 - smoothstep(0.0, 0.05, thread)) * (1.0 - smoothstep(0.03, 0.2, min(limb, twig)));
	float figure = max(limbs, max(twigs * 0.8, threads * 0.45));
	// Struck: it runs out from the middle. Gathering: it creeps in from an uneven rim.
	float edge = r + (n - 0.5) * 1.6;
	float struck = smoothstep(0.0, 0.7, front - edge) * step(0.01, front);
	float gathering = smoothstep(1.02 - charge * 0.95, 1.12 - charge * 0.95, out_there + (n - 0.5) * 0.25) * (1.0 - smoothstep(0.94, 1.0, out_there + (fine - 0.5) * 0.12))
			* step(0.001, charge);
	float rim = pow(1.0 - smoothstep(0.0, 0.03 + 0.03 * n, abs(out_there - 0.95 + (n - 0.5) * 0.08 + (fine - 0.5) * 0.03)), 2.0) * step(0.001, charge);
	float middle = (1.0 - smoothstep(0.12, 0.5, out_there + (n - 0.5) * 0.4)) * struck;
	float flicker = 0.7 + 0.3 * sin(TIME * 41.0 + n * 40.0) * sin(TIME * 23.0 + fine * 30.0);
	float core = figure * figure;
	float light = core * struck * heat + (max(limbs * limbs, twigs * twigs * 0.6) * gathering * 0.55 + rim * (0.3 + 0.5 * n)) * (0.25 + 0.75 * charge) * flicker;
	ALBEDO = mix(char_color.rgb * (0.6 + 0.9 * fine), vec3(0.2, 0.18, 0.165), smoothstep(0.55, 0.75, fine) * 0.35);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	NORMAL = raised(VERTEX, FRONT_FACING ? NORMAL : -NORMAL, (fine * 0.05 - figure * 0.06) * struck);
	EMISSION = (embers_at(clamp(light, 0.0, 1.0), hot_color.rgb, cold_color.rgb) * 0.7 * smoothstep(0.0, 0.1, light)
			+ hot_color.rgb * middle * heat * heat * smoothstep(0.52, 0.85, n * 0.7 + fine * 0.3) * 0.7) * (1.0 - fade);
	float alpha = max(smoothstep(0.1, 0.6, figure) * max(struck, gathering * 0.8), max(middle * (0.75 + 0.2 * n), max(rim * 0.8, struck * 0.22 * (1.0 - smoothstep(0.5, 1.0, out_there)))));
	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, n * 0.6 + fine * 0.4);
	ALPHA = clamp(alpha, 0.0, 1.0) * gone * (1.0 - smoothstep(0.7, 1.0, fade));
	// Most of the disc is bare: skipping it here saves lighting it.
	if (ALPHA < 0.012) {
		discard;
	}
}
