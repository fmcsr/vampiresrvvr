shader_type spatial;
// Ground broken by a blow, on a flat disc (Fx.flat_mesh): a crater beaten into the middle with its rim thrown
// up, fissures running out from it to `front` (m), wide and deep near the crater and closing to nothing, and
// pale dust blasted outward in streaks. The fissures have depth: from the game's camera the far wall of each
// one shows, lit, over the dark (or, with `heat`, the glow of glow_color) at its bottom. The mark crumbles away
// with `fade`; seed varies the pattern; crack_count sets how finely it splits.
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "on_ground.gdshaderinc"
#include "ground_mark.gdshaderinc"

uniform float front = 0.0;
uniform float crater = 1.0;
uniform float heat = 0.0;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float crack_count = 9.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform vec4 dark_color : source_color = vec4(0.02, 0.016, 0.014, 1.0);
uniform vec4 dust_color : source_color = vec4(0.4, 0.33, 0.27, 1.0);
// How wide the fissures gape (1 as beaten open by a slam).
uniform float gape = 1.0;

varying vec2 local;
varying vec2 world;
varying vec3 to_eye;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

// How open the ground is at a spot: 1 in a fissure, 0 beside it.
float opened(vec2 at, float around) {
	float r = length(at);
	vec2 way = r > 0.001 ? at / r : vec2(0.0, -1.0);
	float reach = front * (0.5 + 0.75 * texture(noise, way * 0.6 + seed * 0.31).r);
	float width = 0.17 * gape * pow(clamp(1.0 - r / max(reach, 0.01), 0.0, 1.0), 0.75) * (0.45 + 1.1 * texture(noise, at * 0.5 + seed).r);
	float line = fracture(at, seed, around);
	return (1.0 - smoothstep(width * 0.45, width, line)) * smoothstep(0.012, 0.03, width);
}

void fragment() {
	float r = length(local);
	float around = max(1.0, round(crack_count / 7.0));
	float n = texture(noise, world * 0.4 + seed).r;
	float fine = grain(world + seed, 1.3);
	float shown = step(0.05, front);
	float open = opened(local, around) * shown;
	// Where the eye's ray meets the fissure's floor: still open there, it sees the bottom; if not, the far wall.
	vec2 away = -to_eye.xz / max(to_eye.y, 0.1);
	float below = opened(local + away * 0.16, around);
	float further = opened(local + away * 0.34, around);
	float wall = open * (1.0 - below * 0.85);
	float floor_seen = open * below;
	// The crater: a bowl with loose earth in it and a thrown-up rim.
	float edge = r / max(crater, 0.01) + (n - 0.5) * 0.55;
	float bowl = (1.0 - smoothstep(0.35, 1.0, edge)) * shown;
	float rim = exp(-pow((edge - 1.12) * 3.4, 2.0)) * shown;
	// Dust blown out along the ground, in streaks.
	vec2 out_dir = r > 0.001 ? local / r : vec2(0.0, -1.0);
	float streak = texture(noise, out_dir * 1.5 + vec2(r * 0.04, seed)).r;
	float dust = smoothstep(crater * 0.8, crater * 1.25, r) * (1.0 - smoothstep(front * 0.3, front * 1.0, r + (streak - 0.5) * front * 1.1))
			* smoothstep(0.3, 0.75, streak * 0.6 + n * 0.45) * shown;
	vec3 earth = dust_color.rgb * vec3(0.52, 0.47, 0.43) * (0.6 + 0.8 * fine);
	vec3 color = mix(dust_color.rgb * (0.75 + 0.5 * fine), earth, clamp(bowl + rim, 0.0, 1.0));
	color = mix(color, earth * 0.75, wall);
	color = mix(color, dark_color.rgb, clamp(floor_seen + bowl * 0.35 * (1.0 - fine), 0.0, 1.0));
	float height = 0.16 * rim - 0.3 * bowl + 0.05 * fine - 0.12 * open;
	ALBEDO = color;
	ROUGHNESS = 0.97;
	SPECULAR = 0.12;
	NORMAL = raised(VERTEX, FRONT_FACING ? NORMAL : -NORMAL, height);
	// Molten light at the bottom, thrown up onto the walls.
	float molten = floor_seen * (0.55 + 0.75 * further) + wall * 0.28 + bowl * smoothstep(0.5, 0.75, n * 0.5 + fine * 0.5) * 0.8;
	EMISSION = embers_at(clamp(heat * (0.62 + 0.55 * n), 0.0, 1.0), glow_color.rgb, glow_color.rgb * vec3(0.75, 0.3, 0.2))
			* molten * smoothstep(0.0, 0.12, heat) * (1.0 - fade) * mix(1.0, 0.3, smoothstep(crater, max(front, crater + 0.1), r));
	float alpha = max(open, max(clamp(bowl * 1.1, 0.0, 0.94), max(rim * 0.85, dust * 0.42)));
	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, n * 0.6 + fine * 0.4);
	ALPHA = clamp(alpha, 0.0, 1.0) * gone * (1.0 - smoothstep(0.75, 1.0, fade));
	// Most of the disc is bare: skipping it here saves lighting it.
	if (ALPHA < 0.012) {
		discard;
	}
}
