shader_type spatial;
// Frost spreading over the ground on a flat disc or slice that opens toward -Z (Fx.flat_mesh), out to
// `front` (m): crystalline ice in pale whites and blues with bright cracks between the crystals, a
// glittering surface and a bright rim along the spreading edge (`rim`). melt (0..1) breaks it up at
// the end.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform float half_angle = 3.1416;
uniform float front = 0.0;
uniform float melt = 0.0;
uniform float rim = 1.0;
uniform vec4 frost_color : source_color = vec4(0.74, 0.87, 0.98, 1.0);
uniform vec4 deep_color : source_color = vec4(0.52, 0.7, 0.9, 1.0);
uniform vec4 rim_color : source_color = vec4(0.82, 0.96, 1.0, 1.0);

varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float r = length(local);
	float angle = atan(local.x, -local.y);
	float to_side = half_angle > 3.14 ? 99.0 : (half_angle - abs(angle)) * r;
	float n = texture(noise, world * 0.3).r;
	float n_big = texture(noise, world * 0.07 + 0.2).r;
	float ragged = (n_big - 0.5) * 1.4 + (n - 0.5) * 0.5;
	float inside = smoothstep(0.0, 0.3, front - r + ragged) * smoothstep(0.0, 0.5, to_side + ragged);
	float shade = texture(noise, world * 0.33).r;
	vec3 color = mix(deep_color.rgb, frost_color.rgb, smoothstep(0.3, 0.72, shade));
	float crack = 1.0 - smoothstep(0.0, 0.05, texture(cells, world * 0.42).r);
	float fine = 1.0 - smoothstep(0.0, 0.03, texture(cells, world * 1.1 + 0.37).r);
	color = mix(color, rim_color.rgb * 1.5, max(crack * 0.75, fine * 0.35));
	float glint = smoothstep(0.84, 0.94, texture(noise, world * 3.3).r) * (0.5 + 0.5 * sin(TIME * 5.0 + n * 40.0));
	color += vec3(2.2) * glint;
	float edge = (1.0 - smoothstep(0.0, 0.8, abs(front - r + ragged * 0.8))) * rim;
	color = mix(color, rim_color.rgb * 2.4, edge);
	// Patches of thicker frost, and feathers of it running out from the center.
	float patch = smoothstep(0.32, 0.72, texture(noise, world * 0.11 + 0.6).r);
	vec2 out_dir = r > 0.001 ? local / r : vec2(0.0);
	float feather = smoothstep(0.45, 0.85, texture(noise, out_dir * 2.2 + vec2(r * 0.05, 0.0)).r);
	float thick = 0.22 + 0.32 * patch + 0.22 * feather + 0.3 * crack + 0.12 * fine + 0.4 * edge;
	float melted = smoothstep(melt - 0.04, melt + 0.04, n * 0.75 + n_big * 0.2 + 0.04);
	ALBEDO = color;
	ALPHA = clamp(inside * thick * melted, 0.0, 1.0) * smoothstep(0.15, 0.5, r);
}
