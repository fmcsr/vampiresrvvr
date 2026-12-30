shader_type spatial;
// The fortress's ground: four photo-scanned surfaces laid on the world from above. The base (a) is mud
// trampled by an army; drier, stony patches (d), burned, ashy ground (b) and remnants of old paving (c)
// lie over it. Each patch's edge follows the surfaces' own relief (the lower parts give way first), the
// base is laid a second time at another scale and swapped in patches, and broad shades of warm and cold
// lie on top, so the tiling doesn't show. Water stands in the mud's hollows: dark, flat and glossy, it
// catches the fires. Normal, roughness and occlusion come from each surface's maps.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D albedo_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_b : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_c : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_c : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_d : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_d : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Metres one tile of each surface covers, and the size of the patches and of the broad shading.
uniform float tile_a = 5.5;
uniform float tile_b = 2.6;
uniform float tile_c = 3.2;
uniform float tile_d = 4.0;
uniform float patch_size = 24.0;
uniform float shade_size = 60.0;
// How much of the ground each overlay covers (0..1), and how crisp their edges are.
uniform float amount_b = 0.2;
uniform float amount_c = 0.22;
uniform float amount_d = 0.3;
uniform float sharpness = 5.0;
uniform vec4 tint_a : source_color = vec4(1.0);
uniform vec4 tint_b : source_color = vec4(1.0);
uniform vec4 tint_c : source_color = vec4(1.0);
uniform vec4 tint_d : source_color = vec4(1.0);
// How dark the broad shading gets, and how much of the mud holds water.
uniform float shade = 0.35;
uniform float water = 0.35;
// How far the mud's own colors are drawn towards their average, how strong all the relief is, and the
// least roughness dry ground has: seen from high above, fine contrast and glints only turn to noise
// that the fighters get lost in.
uniform float calm : hint_range(0.0, 1.0) = 0.5;
uniform float relief = 0.6;
// 1: the base is laid a second time, larger and turned, in patches (mud); 0: once (paving).
uniform float second_base : hint_range(0.0, 1.0) = 1.0;
uniform float least_roughness = 0.62;
// How far (m) paving laid in rows strays from a straight line, so its joints don't rule across the yard.
uniform float waver = 0.0;
// How much dry ground glints.
uniform float shine = 0.3;
// 1: earth heaped up by the ruins' pieces (ruins_kit.py), darkened by its vertex colors; the same surface
// as the ground around it, so a grave's mound or a crater's lip grows out of the ground without a seam.
uniform float vertex_shade : hint_range(0.0, 1.0) = 0.0;
// 1: water stands on it where nothing darkens it (the banks of the lava river, which end as plain ground).
uniform float pools : hint_range(0.0, 1.0) = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The textures run along world x and -z (up in the image), the same on every piece however it is turned.
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) * mat3(MODEL_MATRIX));
	BINORMAL = normalize(vec3(0.0, 0.0, -1.0) * mat3(MODEL_MATRIX));
}

// How much an overlay of relief `lift` (its occlusion) and coverage mask covers a base of relief `under`.
float cover(float lift, float under, float mask, float amount) {
	return clamp((lift + (mask - 1.0 + amount) * 2.0 - under) * sharpness + 0.5, 0.0, 1.0);
}

// A surface's color with its contrast drawn in towards its average.
vec3 calmed(sampler2D surface, vec2 uv) {
	return mix(texture(surface, uv).rgb, textureLod(surface, uv, 7.0).rgb, calm);
}

void fragment() {
	vec2 at = world.xz;
	vec2 uv_a = (at + waver * vec2(sin(at.y * 0.21 + 1.3) + 0.5 * sin(at.y * 0.57), sin(at.x * 0.24) + 0.5 * sin(at.x * 0.51 + 2.1))) / tile_a;
	vec2 uv_a2 = at.yx / (tile_a * 1.63) + vec2(0.37, 0.61);
	float swap = smoothstep(0.38, 0.62, texture(mask_noise, at / (patch_size * 0.55) + 0.71).r) * second_base;
	vec3 arm = mix(texture(arm_a, uv_a).rgb, texture(arm_a, uv_a2).rgb, swap);
	vec3 raw = mix(texture(albedo_a, uv_a).rgb, texture(albedo_a, uv_a2).rgb, swap);
	vec3 albedo = mix(calmed(albedo_a, uv_a), calmed(albedo_a, uv_a2), swap) * tint_a.rgb;
	vec3 turned = texture(normal_a, uv_a2).rgb;
	vec3 normal = mix(texture(normal_a, uv_a).rgb, vec3(1.0 - turned.g, 1.0 - turned.r, turned.b), swap);
	// Pools: broad, smooth hollows (blurred noise), their shores drawn by the mud's own lumps.
	float basin = textureLod(mask_noise, at / 26.0 + 0.23, 3.5).r * 0.7 + textureLod(mask_noise, at / 9.0 + 0.47, 3.0).r * 0.3;
	basin += (0.12 - dot(raw, vec3(0.333))) * 0.35;
	float shore = 1.0 - water;
	float wet = smoothstep(shore, shore + 0.035, basin);
	float damp = smoothstep(shore - 0.07, shore + 0.01, basin);
	vec2 uv_d = at / tile_d;
	vec3 arm_d_now = texture(arm_d, uv_d).rgb;
	float weight_d = cover(arm_d_now.r, arm.r, texture(mask_noise, at / (patch_size * 0.7) + vec2(0.11, 0.83)).r, amount_d);
	albedo = mix(albedo, calmed(albedo_d, uv_d) * tint_d.rgb, weight_d);
	normal = mix(normal, texture(normal_d, uv_d).rgb, weight_d);
	arm = mix(arm, arm_d_now, weight_d);
	vec2 uv_b = at / tile_b;
	vec3 arm_b_now = texture(arm_b, uv_b).rgb;
	float weight_b = cover(arm_b_now.r, arm.r, texture(mask_noise, at / patch_size).r, amount_b);
	albedo = mix(albedo, calmed(albedo_b, uv_b) * tint_b.rgb, weight_b);
	normal = mix(normal, texture(normal_b, uv_b).rgb, weight_b);
	arm = mix(arm, arm_b_now, weight_b);
	vec2 uv_c = at / tile_c;
	vec3 arm_c_now = texture(arm_c, uv_c).rgb;
	float weight_c = cover(arm_c_now.r, arm.r, texture(mask_noise, at / (patch_size * 0.8) + vec2(0.53, 0.19)).r, amount_c);
	albedo = mix(albedo, texture(albedo_c, uv_c).rgb * tint_c.rgb, weight_c);
	normal = mix(normal, texture(normal_c, uv_c).rgb, weight_c);
	arm = mix(arm, arm_c_now, weight_c);
	wet *= (1.0 - weight_c * 0.85) * (1.0 - vertex_shade * (1.0 - pools * smoothstep(0.93, 1.0, COLOR.r)));
	float broad = texture(mask_noise, at / shade_size + 0.37).r;
	albedo *= 1.0 - shade * smoothstep(0.35, 0.8, broad);
	albedo *= mix(vec3(1.06, 1.0, 0.92), vec3(0.94, 0.98, 1.04), smoothstep(0.3, 0.7, texture(mask_noise, at / 41.0 + 0.9).r));
	// Damp mud darkens round the water before it turns to a still surface.
	// Seen from above, a pool shows its murky bottom more than the sky.
	ALBEDO = mix(albedo * mix(1.0, 0.68, damp), albedo * 0.3 + vec3(0.02, 0.018, 0.016), wet) * mix(vec3(1.0), COLOR.rgb, vertex_shade);
	NORMAL_MAP = mix(normal, vec3(0.5, 0.5, 1.0), wet * 0.96);
	NORMAL_MAP_DEPTH = relief;
	ROUGHNESS = mix(mix(max(arm.g, least_roughness), least_roughness * 0.75, damp), 0.06, wet);
	SPECULAR = mix(shine, 0.95, wet);
	AO = mix(arm.r, 1.0, wet);
	AO_LIGHT_AFFECT = 0.35;
}
