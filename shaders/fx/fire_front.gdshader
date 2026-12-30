shader_type spatial;
// A wall of fire (or of shadow) rolling out over the ground, on a stack of flat slices opening toward -Z
// (PowerFx.front_mesh): each slice lies a little higher than the one below and holds less of it, so from
// above the wall has body. Its edge runs out unevenly to `front` (m); behind it the flames thin out over
// `thickness` (m), cooling into soot. As heat goes from 1 to 0 the fire dies: it is torn into ever fewer
// tongues, hot to the end, rather than reddening as a sheet. amount thins all of it out.
// UV2.x is how high in the stack a slice is (0..1). Premultiplied: the flames shine, the soot darkens.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float half_angle = 0.7;
uniform float front = 0.0;
uniform float thickness = 3.0;
uniform float height = 1.7;
uniform float heat = 1.0;
uniform float amount = 1.0;
uniform float intensity = 1.0;
uniform float seed = 0.0;
// The flames from their coolest to their hottest, and the soot.
uniform vec4 cool_color : source_color = vec4(0.55, 0.04, 0.0, 1.0);
uniform vec4 fire_color : source_color = vec4(1.0, 0.3, 0.035, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.72, 0.3, 1.0);
uniform vec4 soot_color : source_color = vec4(0.02, 0.015, 0.012, 1.0);
uniform float soot = 0.55;
// How much of the wall's body one slice holds (they were tuned as 7 full ones).
uniform float share = 0.44;
// How far apart the slices are (as a share of the stack).
uniform float step_up = 0.0667;

varying vec2 local;
varying float level;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	level = UV2.x;
	float r = length(local);
	vec2 way = r > 0.001 ? local / r : vec2(0.0);
	// It rears up at its edge and leans back as it runs.
	float rise = smoothstep(front - thickness, front - 0.6, r) * 0.75 + 0.25;
	VERTEX.y += level * height * rise;
	VERTEX.xz -= way * level * height * 0.3;
}

void fragment() {
	float r = length(local);
	if (r > front + 1.5 || r < front - thickness - 1.5) {
		// Nowhere near the fire.
		discard;
	} else {
		// Each pixel reads its slice a little higher or lower, otherwise every frame (interleaved gradient noise),
		// which hides the steps between the slices.
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588238 * floor(mod(TIME, 1.0) * 60.0), vec2(0.06711056, 0.00583715))));
		float high = level + (jitter - 0.5) * step_up;
		vec2 way = r > 0.001 ? local / r : vec2(0.0, -1.0);
		float angle = atan(local.x, -local.y);
		float to_side = half_angle > 3.14 ? 9.0 : (half_angle - abs(angle)) * r;
		float lobes = texture(noise, way * 0.75 + seed).r - 0.5;
		float ahead = front + lobes * 2.6 - r + (high - level) * height * 0.8;
		float across = smoothstep(0.0, 0.5, ahead) * (1.0 - smoothstep(thickness * 0.2, thickness, ahead));
		// Flames stream back from the edge and curl up through the stack. Read by angle, they are finer the
		// nearer they are (10 turns of the noise go round a whole circle, so it closes).
		vec2 flow = vec2(angle * 1.5915, (r - front) * 0.13 + TIME * 0.8 - high * 0.08) + vec2(seed + high * 0.02, 0.0);
		vec2 bend = vec2(texture(noise, flow * vec2(1.0, 1.4) + 0.31).r, texture(noise, flow * vec2(1.0, 1.4) + 0.77).r) - 0.5;
		float big = texture(noise, flow + bend * vec2(0.3, 0.6), 1.0).r;
		float fine = texture(noise, flow * vec2(3.0, 2.4) + bend * 1.2 + vec2(0.0, TIME * 0.9), 1.6).r;
		float thick = across * 1.2 + (big * 0.58 + fine * 0.42 - 0.5) * 3.1 - high * 1.0 - 0.3;
		thick *= smoothstep(-0.2, 0.9, to_side + lobes) * smoothstep(0.3, 1.2, r) * step(0.001, across);
		float torn = thick - (1.0 - heat) * 1.9;
		float burning = clamp(torn * 1.25, 0.0, 1.0) * mix(0.75, 1.0, heat) * (1.0 - 0.45 * smoothstep(0.15, 1.0, ahead / thickness));
		vec3 flame = mix(cool_color.rgb * 0.5, fire_color.rgb, smoothstep(0.05, 0.45, burning));
		flame = mix(flame, hot_color.rgb, smoothstep(0.5, 0.95, burning));
		flame *= smoothstep(0.0, 0.55, burning) * (0.28 + 0.62 * burning * burning);
		float dark = clamp(thick * 1.6, 0.0, 1.0) * soot * smoothstep(0.0, 0.6, ahead / thickness + (1.0 - heat));
		float cover = 1.0 - pow(1.0 - clamp(dark + smoothstep(0.1, 0.6, burning) * 0.35, 0.0, 0.98), share);
		ALBEDO = (flame * intensity * share + soot_color.rgb * cover) * amount;
		ALPHA = cover * amount;
	}
}
