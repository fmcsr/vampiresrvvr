shader_type spatial;
// The links of a chain run out of the hero's hand (ChainBlade): forged iron that glows red-hot in uneven patches
// creeping along it, the more the nearer a link is to the blade. An instance's color says how near that is (red) and
// tells one link from another (green). flash 1 is all of it white-hot, and as it falls to 0 it cools back to that.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 iron_color : source_color = vec4(0.36, 0.35, 0.35, 1.0);
// Red-hot, and where it's hottest.
uniform vec4 glow_color : source_color = vec4(1.0, 0.12, 0.02, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float flash = 0.0;

varying vec3 local;
varying vec2 link;

void vertex() {
	local = VERTEX;
	link = COLOR.rg;
}

void fragment() {
	float grain = texture(noise, local.xy * 1.7 + local.z * 1.3 + link.y * 5.0).r;
	float fine = texture(noise, local.zx * 4.1 + local.y * 2.3).r;
	float hot = link.x * link.x * 0.85 * (0.7 + 0.5 * texture(noise, vec2(local.y * 0.8 + link.y * 3.0, TIME * 0.9 + local.x)).r);
	hot = clamp(max(hot, flash * 1.15), 0.0, 1.15);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 glow = glow_color.rgb * glow_color.rgb * smoothstep(0.02, 0.45, hot) * 0.4
			+ glow_color.rgb * smoothstep(0.3, 0.75, hot) * 0.45
			+ hot_color.rgb * smoothstep(0.6, 1.1, hot) * 1.9;
	// A glow hides the metal's own color.
	ALBEDO = iron_color.rgb * (0.55 + 0.75 * grain) * (1.0 - 0.85 * smoothstep(0.1, 0.6, hot));
	METALLIC = 0.75 * (1.0 - smoothstep(0.1, 0.6, hot));
	ROUGHNESS = 0.3 + 0.35 * fine;
	EMISSION = glow * (0.75 + 0.6 * edge);
}
