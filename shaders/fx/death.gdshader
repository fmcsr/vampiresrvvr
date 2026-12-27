shader_type spatial;
// The horde's dead (Ragdoll): a skeleton's own painted surface, which can char and glow like coal, frost
// over, light up in a bolt's flash and crumble away to ash, bone by bone. The vertices' color says what
// each is made of (red: 0 bone, 0.5 cloth, 1 wood and metal, see ModelTools) and holds a number of each
// bone's own (green). The eyes are a surface of their own that only glows and goes out.
render_mode cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
// Roughness in green, metal in blue.
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// The eyes' surface: their color (with its glow) instead of all the rest.
uniform bool eyes = false;
uniform vec3 eye_color = vec3(0.0);

// How burnt it is, how hot the coal still glows, how much of it has crumbled away.
instance uniform float charred : instance_index(0) = 0.0;
instance uniform float heat : instance_index(1) = 0.0;
instance uniform float crumbled : instance_index(2) = 0.0;
instance uniform float frost : instance_index(3) = 0.0;
// 1: lit up white, -1: a black shape.
instance uniform float flash : instance_index(4) = 0.0;
instance uniform float eye_light : instance_index(5) = 1.0;
// What still glows at its edges (the spirit that held it together), its strength in the alpha.
instance uniform vec4 aura : source_color, instance_index(6) = vec4(0.0);

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	if (eyes) {
		if (crumbled > 0.6) {
			discard;
		}
		ALBEDO = vec3(0.01);
		EMISSION = eye_color * eye_light + vec3(max(flash, 0.0)) * 3.0;
		ROUGHNESS = 1.0;
	} else {
		float grain = texture(noise, UV * 5.0).r;
		// Cloth goes first, wood and metal stay.
		float hold = 0.1 + 0.62 * grain + 0.38 * COLOR.g - (abs(COLOR.r - 0.5) < 0.2 ? 0.25 : 0.0);
		float left = hold - crumbled * 1.15;
		bool lasts = COLOR.r > 0.8;
		if (crumbled > 0.0 && !lasts && left < 0.0) {
			discard;
		}
		vec3 color = texture(albedo_texture, UV).rgb;
		vec3 orm = texture(orm_texture, UV).rgb;
		float coal = texture(noise, UV * 2.3 + 0.4).r;
		vec3 burnt = mix(vec3(0.012, 0.011, 0.011), vec3(0.075, 0.07, 0.068), smoothstep(0.45, 0.8, coal));
		color = mix(color, lasts ? color * 0.25 : burnt, charred);
		float light = dot(color, vec3(0.3, 0.6, 0.1));
		color = mix(color, vec3(0.23, 0.38, 0.52) * (0.35 + 1.5 * light) + vec3(0.17) * smoothstep(0.5, 0.75, grain), frost * 0.85);
		ALBEDO = flash < 0.0 ? color * (1.0 + flash) : color;
		ROUGHNESS = mix(mix(orm.g, 0.95, charred * 0.8), 0.22, frost);
		METALLIC = orm.b * (1.0 - frost) * (1.0 - 0.6 * charred);
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		// Coal: the cracks glow, and the edge that is crumbling.
		float seam = texture(noise, UV * 6.0 + 0.7).r;
		float cracks = smoothstep(0.03, 0.0, abs(seam - 0.5)) * (0.6 + 0.4 * sin(TIME * 5.0 + COLOR.g * 40.0 + coal * 9.0));
		float edge = crumbled > 0.0 && !lasts ? smoothstep(0.06, 0.0, left) : 0.0;
		vec3 glow = vec3(1.0, 0.24, 0.04) * (cracks * 1.7 * (lasts ? 0.2 : 1.0) + edge * 3.5) * heat;
		glow += vec3(0.2, 0.5, 0.9) * rim * frost * 0.4;
		// (Squared, the color keeps its hue; thin bones are all edge.)
		glow += aura.rgb * aura.rgb * aura.a * (0.06 + 0.8 * rim);
		glow += vec3(0.75, 0.88, 1.0) * max(flash, 0.0) * 4.0;
		EMISSION = glow;
	}
}
