shader_type spatial;
// The bow and arrow of Piercing Arrow (HeroBow; models/hero/bow.gltf): wood, horn, leather and steel that take
// shape out of light, from the grip out to the tips (shown 0..1), glow along their runes as the string comes back
// (heat), and burn away in motes once the arrow is gone (gone 0..1). axis is the way it grows, over extent (m).
render_mode cull_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(0.3, 0.2, 0.1, 1.0);
uniform float metallic = 0.0;
uniform float roughness = 0.6;
// 1 for the runes, 0 for the rest.
uniform float rune = 0.0;
uniform vec4 light_color : source_color = vec4(0.62, 0.92, 0.72, 1.0);
uniform vec3 axis = vec3(0.0, 1.0, 0.0);
uniform float extent = 0.66;
uniform float shown = 1.0;
uniform float gone = 0.0;
uniform float heat = 0.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float grain = texture(noise, local.yz * 5.0 + local.x * 3.0).r;
	float at = abs(dot(local, axis)) / extent;
	float forming = shown * 1.35 - at - grain * 0.3;
	float burning = grain * 0.7 + (1.0 - at) * 0.3 + 0.02 - gone * 1.05;
	if (min(forming, burning) < 0.0) {
		discard;
	}
	float edge = max(1.0 - smoothstep(0.0, 0.16, forming), (1.0 - smoothstep(0.0, 0.12, burning)) * step(0.001, gone));
	float fresh = 1.0 - smoothstep(0.75, 1.0, shown);
	float facing = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = mix(albedo.rgb, light_color.rgb, rune);
	METALLIC = metallic * (1.0 - rune);
	ROUGHNESS = roughness;
	EMISSION = light_color.rgb * (edge * 5.0 + rune * (0.8 + heat * 5.0) + fresh * 1.2 + facing * facing * (0.12 + heat * 0.5));
}
