shader_type spatial;
// Scorched ground on a flat slice or disc that opens toward -Z (Fx.flat_mesh): char and soot where
// the fire has passed (out to `front`, m), with ragged edges, and cracks and specks of embers glowing
// in it that cool from hot to cold as `heat` falls from 1 to 0. Then it fades out with `fade`.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform float half_angle = 0.7;
uniform float front = 0.0;
uniform float heat = 1.0;
uniform float fade = 0.0;
uniform vec4 char_color : source_color = vec4(0.035, 0.028, 0.025, 1.0);
uniform vec4 soot_color : source_color = vec4(0.11, 0.085, 0.07, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform vec4 cold_color : source_color = vec4(0.6, 0.05, 0.0, 1.0);
// How dark the char is (0..1) and how many embers glow in it.
uniform float char_strength = 1.0;
uniform float ember_amount = 1.0;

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
	float n = texture(noise, world * 0.33).r;
	float n_big = texture(noise, world * 0.08 + 0.3).r;
	float ragged = (n_big - 0.5) * 1.8 + (n - 0.5) * 0.5;
	float burned = smoothstep(-0.1, 0.7, front - r + ragged) * smoothstep(-0.2, 0.9, to_side + ragged * 0.7)
			* smoothstep(0.3, 1.0, r + ragged * 0.3);
	vec3 color = mix(char_color.rgb, soot_color.rgb, smoothstep(0.35, 0.8, n));
	float crack = 1.0 - smoothstep(0.0, 0.08, texture(cells, world * 0.17).r);
	float speck = smoothstep(0.7, 0.82, texture(noise, world * 1.4).r);
	float embers = max(crack * smoothstep(0.3, 0.7, n), speck) * burned * ember_amount;
	float pulse = 0.75 + 0.25 * sin(TIME * 4.0 + n * 12.0);
	vec3 ember_color = mix(cold_color.rgb, hot_color.rgb, heat) * (0.6 + 3.2 * heat * heat) * pulse;
	float glow = embers * smoothstep(0.0, 0.25, heat);
	ALBEDO = mix(color, ember_color, glow);
	ALPHA = clamp(burned * (0.6 + 0.3 * n) * char_strength + glow, 0.0, 1.0) * (1.0 - fade);
}
