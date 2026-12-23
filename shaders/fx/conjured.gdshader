shader_type spatial;
// Something solid that a power calls up: Sword Rain's swords, Bone Shield's ribs, the Piercing Arrow. Old
// steel, wood or bone lit by the scene, with spirit light caught in its edges and running along it, that is
// eaten away from noise as `dissolve` goes from 0 to 1, its edges burning in the spirit's color. The vertex
// colors are the kit's (art/blender/fx_kit.py): green occlusion, blue the part (0 the blade, 0.5 the
// fittings, 1 the grip or the vanes).
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 blade_color : source_color = vec4(0.32, 0.33, 0.35, 1.0);
uniform vec4 fitting_color : source_color = vec4(0.16, 0.14, 0.12, 1.0);
uniform vec4 grip_color : source_color = vec4(0.07, 0.05, 0.04, 1.0);
uniform float metal = 0.85;
uniform float rough = 0.42;
uniform vec4 spirit_color : source_color = vec4(0.55, 0.78, 1.0, 1.0);
// Spirit light in the edges, and over the whole of it (just conjured, or hot from a blow).
uniform float spirit = 0.7;
uniform float flush = 0.0;
uniform float dissolve = 0.0;
uniform float grain = 1.0;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float n = texture(noise, vec2(v_local.x + v_local.z * 0.7, v_local.y) * 0.55 * grain).r;
	float fine = texture(noise, vec2(v_local.x - v_local.z, v_local.y * 0.8) * 1.9 * grain + 0.3).r;
	float keep = n * 0.55 + fine * 0.45;
	if (keep < dissolve * 0.9 - 0.02) {
		discard;
	}
	float part = COLOR.b;
	vec3 color = mix(blade_color.rgb, mix(fitting_color.rgb, grip_color.rgb, smoothstep(0.7, 0.8, part)), smoothstep(0.2, 0.3, part));
	float worn = smoothstep(0.45, 0.7, n * 0.6 + fine * 0.4);
	ALBEDO = color * (0.55 + 0.75 * fine) * mix(1.0, 0.55, worn) * COLOR.g;
	METALLIC = metal * (1.0 - smoothstep(0.7, 0.8, part)) * (1.0 - 0.5 * worn);
	ROUGHNESS = clamp(rough + 0.35 * worn, 0.05, 1.0);
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float runs = smoothstep(0.55, 0.8, texture(noise, vec2(v_local.x * 0.6, v_local.y * 0.35 - TIME * 0.5)).r);
	float burning = (1.0 - smoothstep(0.0, 0.14, keep - dissolve * 0.9 + 0.02)) * step(0.001, dissolve);
	EMISSION = spirit_color.rgb * (spirit * (edge * 1.3 + runs * 0.3) + flush * (0.35 + 1.4 * edge) + burning * 2.6);
}
