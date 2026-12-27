shader_type spatial;
// The Blood Bond on the weapon in hand (its material_overlay): blood creeps up it from the hilt as `heat` goes from 0
// to 1 and covers it, wet and dark, running down it in slow streams with a faint light in them that beats with `beat`.
// Every weapon stands on its grip along +Y (art/blender/weapons.py), so the grip itself stays clean.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float heat = 0.0;
uniform float beat = 0.0;
uniform vec4 blood : source_color = vec4(0.36, 0.004, 0.006, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.06, 0.03, 1.0);
// Where it starts (m up from the middle of the grip), and how far up the longest weapon goes.
uniform float hilt = 0.09;
uniform float reach = 1.3;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	VERTEX += NORMAL * 0.005;
}

void fragment() {
	float up = v_local.y - hilt;
	float streams = texture(noise, vec2((v_local.x + v_local.z) * 2.6, v_local.y * 0.45 + TIME * 0.10)).r;
	float fine = texture(noise, vec2((v_local.x - v_local.z) * 5.0, v_local.y * 1.4 + TIME * 0.22)).r;
	float there = smoothstep(0.0, 0.05, up) * smoothstep(0.0, 0.10, heat * 1.3 - up / reach + (streams - 0.5) * 0.25);
	float thick = smoothstep(0.18, 0.55, streams * 0.75 + fine * 0.35);
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	ALBEDO = blood.rgb * (0.5 + 0.8 * thick);
	ROUGHNESS = 0.16;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	EMISSION = glow.rgb * (0.10 + 0.55 * smoothstep(0.55, 0.85, fine * 0.5 + streams * 0.5) + 0.5 * edge) * (0.35 + 0.9 * beat);
	ALPHA = there * mix(0.72, 0.96, thick);
}
