shader_type spatial;
// Frost racing over the ground on a flat disc or slice that opens toward -Z (Fx.flat_mesh), out to `front`
// (m): a skin of dark, glassy ice that mirrors the fires and the moon, hoarfrost in drifts over it that
// grows in feathers toward the edge, a few long cracks, and an edge of spikes. `rim` lights the spreading edge. melt (0..1) breaks
// the sheet into floes that shrink and leave wet ground.
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "on_ground.gdshaderinc"
#include "ground_mark.gdshaderinc"

uniform float half_angle = 3.1416;
uniform float front = 0.0;
uniform float melt = 0.0;
uniform float rim = 1.0;
uniform vec4 frost_color : source_color = vec4(0.4, 0.44, 0.47, 1.0);
uniform vec4 deep_color : source_color = vec4(0.028, 0.055, 0.078, 1.0);
uniform vec4 rim_color : source_color = vec4(0.55, 0.85, 1.0, 1.0);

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
	float n = texture(noise, world * 0.3).r;
	float fine = grain(world + 0.2, 1.2);
	float broad = texture(noise, world * 0.09 + 0.2).r;
	float out_there = smoothstep(0.15, 1.0, r / max(front, 0.1));
	// The edge: spikes of ice running ahead of the sheet.
	float spike = fracture(local, 0.63, 3.0);
	float ahead = (0.32 - spike) * 3.0 + (broad - 0.5) * 2.0 + (n - 0.5) * 0.6;
	float inside = smoothstep(0.0, 0.2, front - r + ahead) * smoothstep(0.0, 0.3, to_side + ahead);
	// Hoarfrost lies in drifts, thickest toward the edge, where it grows in feathers that point outward;
	// between the drifts the ice is clear and dark, split by a few long cracks.
	float feather = 1.0 - smoothstep(0.02, 0.24, fracture(local * 1.7, 0.31, 4.0));
	float drift = smoothstep(0.46, 0.72, broad * 0.55 + n * 0.45 + 0.12 * out_there);
	float hoar = clamp(drift * (0.45 + 0.5 * fine) + feather * smoothstep(0.6, 1.0, out_there) * 0.75 + out_there * out_there * 0.2, 0.0, 1.0);
	float plate = fracture(local * 0.55, 0.12, 1.0);
	float split = (1.0 - smoothstep(0.0, 0.03, plate)) * smoothstep(0.35, 0.6, n + 0.1);
	vec3 color = mix(deep_color.rgb * (0.6 + 0.8 * n), frost_color.rgb * (0.6 + 0.45 * fine), hoar);
	ALBEDO = mix(color, frost_color.rgb, split * 0.55);
	ROUGHNESS = mix(0.42, 0.9, hoar);
	SPECULAR = 0.25;
	NORMAL = raised(VERTEX, FRONT_FACING ? NORMAL : -NORMAL, (hoar * 0.05 + broad * 0.18 + n * 0.03 - split * 0.04) * inside);
	float edge = (1.0 - smoothstep(0.0, 0.34, abs(front - r + ahead - 0.12))) * rim;
	EMISSION = rim_color.rgb * (edge * edge * 0.6 + (0.02 + 0.05 * split) * (1.0 - melt));
	// Melting: it lets go along its cracks first, and the drifts last.
	float left = smoothstep(melt * 1.3 - 0.12, melt * 1.3, 0.1 + min(plate, 0.4) * 0.7 + n * 0.4 + hoar * 0.25 + (1.0 - out_there) * 0.08);
	ALPHA = clamp(inside * mix(0.7 + 0.25 * hoar, 0.95, edge), 0.0, 1.0) * left * smoothstep(0.1, 0.5, r + 0.25) * (1.0 - smoothstep(0.85, 1.0, melt));
	// Most of the disc is bare: skipping it here saves lighting it.
	if (ALPHA < 0.012) {
		discard;
	}
}
