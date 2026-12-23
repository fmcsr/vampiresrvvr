shader_type spatial;
// A solid piece thrown by a blow (fx_tumble moves it): rock, bone or ice in the particle's COLOR, lit by the
// scene. COLOR.a below 1 makes it a hot coal: the less alpha, the hotter it starts, and it cools as it
// ages. It shrinks away at the end of its life.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float roughness_value = 0.9;
uniform float specular_value = 0.3;
// How bright its tint is taken (bone is thrown in colors meant to glow).
uniform float tone = 1.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.42, 0.1, 1.0);
// Light caught in its edges (ice).
uniform float rim_light = 0.0;

varying float v_life;
varying vec4 v_tint;
varying vec3 v_local;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_tint = COLOR;
	v_local = VERTEX + INSTANCE_CUSTOM.x * 7.0;
	VERTEX *= 1.0 - smoothstep(0.82, 1.0, v_life);
}

void fragment() {
	float grain = texture(noise, v_local.xz * 0.6 + v_local.y * 0.43).r;
	float heat = (1.0 - v_tint.a) * (1.0 - smoothstep(0.1, 0.9, v_life));
	ALBEDO = v_tint.rgb * tone * (0.55 + 0.8 * grain) * (1.0 - 0.6 * heat);
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow_color.rgb * smoothstep(0.62 - 0.4 * heat, 0.8, grain + 0.25 * heat) * heat * heat * 4.0 + v_tint.rgb * edge * rim_light;
}
