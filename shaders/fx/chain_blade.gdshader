shader_type spatial;
// The Whirlwind's blade on a chain (ChainBlade): the dart, the hilt and the links between them, forged steel
// that has turned red-hot. The kit's pieces (art/blender/fx_kit.py) tell their parts by the vertex colors: green
// occlusion, blue the part (0 the blade, 0.25 enamel, 0.5 fittings, 1 the grip); the links (is_link) are all
// iron, and an instance's color says how hot it is (red). heat goes from 0 (cold) to 1; flash 1 is all of it
// white-hot, and as it falls to 0 it cools back to what heat leaves it.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 blade_color : source_color = vec4(0.52, 0.53, 0.56, 1.0);
uniform vec4 iron_color : source_color = vec4(0.36, 0.35, 0.35, 1.0);
uniform vec4 enamel_color : source_color = vec4(0.55, 0.05, 0.06, 1.0);
uniform vec4 grip_color : source_color = vec4(0.25, 0.18, 0.15, 1.0);
// Red-hot, and where it's hottest.
uniform vec4 glow_color : source_color = vec4(1.0, 0.12, 0.02, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float is_link = 0.0;
uniform float heat = 1.0;
uniform float flash = 0.0;

varying vec3 local;
varying vec2 link;

void vertex() {
	local = VERTEX;
	link = COLOR.rg;
}

void fragment() {
	float grain = texture(noise, local.xy * 1.7 + local.z * 1.3 + link.y * is_link * 5.0).r;
	float fine = texture(noise, local.zx * 4.1 + local.y * 2.3).r;
	float part = mix(COLOR.b, 0.5, is_link);
	float dark = mix(COLOR.g, 1.0, is_link);
	float enamel = smoothstep(0.1, 0.14, part) * (1.0 - smoothstep(0.36, 0.4, part));
	float grip = smoothstep(0.7, 0.8, part);
	vec3 steel = mix(blade_color.rgb, iron_color.rgb, smoothstep(0.36, 0.4, part));
	vec3 color = mix(mix(steel * (0.55 + 0.75 * grain), enamel_color.rgb, enamel), grip_color.rgb, grip);
	// Heat, in uneven patches that creep along it: the blade glows from its point back, the links more the
	// nearer they are to it. A glow hides the metal's own color.
	float hot = heat * mix(0.62 + 0.38 * COLOR.r, link.x * link.x * 0.85, is_link);
	hot *= 0.7 + 0.5 * texture(noise, vec2(local.y * 0.8 + link.y * 3.0, TIME * 0.9 + local.x)).r;
	hot = clamp(max(hot, flash * 1.15) * (1.0 - 0.85 * grip), 0.0, 1.15);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 glow = glow_color.rgb * glow_color.rgb * smoothstep(0.02, 0.45, hot) * 0.4
			+ glow_color.rgb * smoothstep(0.3, 0.75, hot) * 0.45
			+ hot_color.rgb * smoothstep(0.6, 1.1, hot) * 1.9;
	ALBEDO = color * dark * (1.0 - 0.85 * smoothstep(0.1, 0.6, hot));
	METALLIC = 0.75 * (1.0 - max(enamel, grip)) * (1.0 - smoothstep(0.1, 0.6, hot));
	ROUGHNESS = mix(0.3 + 0.35 * fine, 0.18, enamel) + 0.3 * grip;
	EMISSION = glow * (0.75 + 0.6 * edge);
}
