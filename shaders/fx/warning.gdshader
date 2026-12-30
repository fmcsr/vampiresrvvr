shader_type spatial;
// A warning on the ground for an attack about to land: a glowing outline in `color` and a fill
// that grows from the start toward the outline as `progress` goes from 0 to 1 (the moment it lands),
// burning brighter at its growing front and flickering with noise. On a disc (Fx.flat_mesh) when
// lane is false, `radius` m across; with lane, on a 1 m plane the node stretches to `lane_length` m
// long and `width` m wide, filling from its start (+z) toward its far end (-z). Additive, so it reads
// on dark ground.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float progress = 0.0;
uniform float fade = 0.0;
// Multiplies everything (fades a standing outline in and out).
uniform float alpha = 1.0;
uniform float intensity = 1.6;
// The outline's width, as a share of the radius (or of the lane's half width).
uniform float outline_width = 0.09;
// How strongly the fill shows inside the outline.
uniform float filling = 1.0;
uniform bool lane = false;
uniform float radius = 4.0;
uniform float lane_length = 10.0;
uniform float width = 2.0;

varying vec2 local;
varying vec2 world;

void vertex() {
	local = lane ? VERTEX.xz * vec2(width, lane_length) : VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float to_edge;
	float filled_to;
	float place;
	if (lane) {
		place = clamp(0.5 - local.y / lane_length, 0.0, 1.0);
		float across = abs(local.x) / (width * 0.5);
		float along_edge = min(place, 1.0 - place) * lane_length / (width * 0.5);
		to_edge = max(across, 1.0 - min(along_edge, 1.0));
		filled_to = progress;
	} else {
		place = length(local) / radius;
		to_edge = place;
		filled_to = progress;
	}
	float n = texture(noise, world * 0.35 + vec2(0.0, TIME * 0.4)).r;
	float outline = smoothstep(1.0 - outline_width, 1.0 - outline_width * 0.3, to_edge) * (1.0 - smoothstep(1.0 - outline_width * 0.15, 1.0, to_edge));
	float inside = 1.0 - smoothstep(filled_to - 0.02, filled_to + 0.005, place);
	float front = exp(-pow((place - filled_to) * 18.0, 2.0)) * step(0.02, progress);
	float fill = inside * (0.18 + 0.28 * n) + front * 0.9;
	float shown = clamp(outline * (0.75 + 0.25 * sin(TIME * 9.0)) + fill * filling, 0.0, 1.0) * step(to_edge, 1.0);
	ALBEDO = color.rgb * intensity * (1.0 + progress);
	ALPHA = shown * (1.0 - fade) * alpha;
}
