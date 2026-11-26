shader_type spatial;
// Cracked ground around an impact, on a flat disc (Fx.flat_mesh): a darkened crater at the center, a
// spray of dust around it, and cracks running out from it to `front` (m), with smaller cracks
// between them near the center. The cracks can glow (glow_color, brighter with `heat`, cooling as it
// falls) and the whole mark fades out with `fade`. seed varies the pattern.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform float front = 0.0;
uniform float crater = 1.0;
uniform float heat = 0.0;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float crack_count = 9.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform vec4 dark_color : source_color = vec4(0.045, 0.038, 0.034, 1.0);
uniform vec4 dust_color : source_color = vec4(0.34, 0.3, 0.25, 1.0);

varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(float x) {
	return fract(sin(x * 127.1 + seed * 31.7) * 43758.5453);
}

void fragment() {
	float r = length(local);
	float angle = atan(local.x, -local.y);
	float n = texture(noise, world * 0.4 + seed).r;
	float n_big = texture(noise, world * 0.1 + seed * 0.37).r;
	// The main cracks: lines out from the center that wiggle, each with its own length.
	float wiggle = (texture(noise, vec2(r * 0.22, angle * 0.4) + seed * 0.71).r - 0.5) * 0.9
			+ (texture(noise, vec2(r * 1.1, angle * 0.4 + 0.5) + seed * 0.37).r - 0.5) * 0.3;
	float lane = (angle + wiggle / max(r, 0.5) + seed) * crack_count / 6.2832;
	float id = floor(lane + 0.5);
	float off_line = abs(lane - id) * 6.2832 / crack_count * r;
	float reach = front * (0.55 + 0.45 * hash(id));
	float along = clamp(r / max(reach, 0.01), 0.0, 1.0);
	float width = mix(0.13, 0.02, along);
	float tip = 1.0 - smoothstep(reach - 0.6, reach, r);
	float main_crack = (1.0 - smoothstep(width * 0.4, width, off_line)) * tip;
	// Only a thin line down the middle of a crack glows.
	float core = (1.0 - smoothstep(width * 0.08, width * 0.3, off_line)) * tip;
	// Smaller cracks between them, near the center.
	float small = (1.0 - smoothstep(0.0, 0.05, texture(cells, world * 0.55 + seed).r))
			* (1.0 - smoothstep(front * 0.25, front * 0.65, r)) * smoothstep(0.15, 0.4, n);
	float crack = max(main_crack, small) * step(0.0, front - 0.05);
	core = max(core, small * 0.5) * step(0.0, front - 0.05);
	float hole = 1.0 - smoothstep(crater * 0.55, crater * 1.15, r + (n - 0.5) * 0.6);
	float dust = smoothstep(crater * 0.7, crater * 1.3, r) * (1.0 - smoothstep(front * 0.5, front * 1.05, r + (n_big - 0.5) * 2.0))
			* (0.35 + 0.65 * n);
	vec3 color = mix(dust_color.rgb * (0.8 + 0.4 * n), dark_color.rgb, max(hole * 0.9, crack));
	float glow = core * smoothstep(0.0, 0.15, heat) * (0.55 + 0.45 * n);
	color = mix(color, glow_color.rgb * (0.4 + 2.4 * heat * heat), glow);
	float alpha = max(crack, max(hole * 0.88, dust * 0.5));
	ALBEDO = color;
	ALPHA = clamp(alpha, 0.0, 1.0) * smoothstep(fade - 0.05, fade + 0.05, n * 0.8 + 0.12);
}
