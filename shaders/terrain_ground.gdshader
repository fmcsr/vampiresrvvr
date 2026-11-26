shader_type spatial;
// The fortress's ground: three photo-scanned surfaces laid on the world from above. The base (a) is
// gravelly dirt; patches of burned, ashy ground (b) and remnants of old paving (c) lie over it. Each
// patch's edge follows the surfaces' own relief (the lower parts give way first), the base is laid a
// second time at another scale and swapped in patches, and a broad, faint shading lies on top, so the
// tiling doesn't show. Normal, roughness and occlusion come from each surface's maps.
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
uniform sampler2D mask_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Metres one tile of each surface covers, and the size of the patches and of the broad shading.
uniform float tile_a = 3.0;
uniform float tile_b = 2.6;
uniform float tile_c = 3.2;
uniform float patch_size = 24.0;
uniform float shade_size = 60.0;
// How much of the ground the burned patches and the paving cover (0..1), and how crisp their edges are.
uniform float amount_b = 0.35;
uniform float amount_c = 0.3;
uniform float sharpness = 5.0;
uniform vec4 tint_a : source_color = vec4(1.0);
uniform vec4 tint_b : source_color = vec4(1.0);
uniform vec4 tint_c : source_color = vec4(1.0);
// How dark the broad shading gets.
uniform float shade = 0.35;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The textures run along world x and -z (up in the image), the same on every piece.
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

// How much an overlay of relief `lift` (its occlusion) and coverage mask covers a base of relief `under`.
float cover(float lift, float under, float mask, float amount) {
	return clamp((lift + (mask - 1.0 + amount) * 2.0 - under) * sharpness + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 uv_a = world.xz / tile_a;
	vec2 uv_a2 = world.xz / (tile_a * 1.73) + vec2(0.37, 0.61);
	vec2 uv_b = world.xz / tile_b;
	vec2 uv_c = world.xz / tile_c;
	float swap = smoothstep(0.38, 0.62, texture(mask_noise, world.xz / (patch_size * 0.55) + 0.71).r);
	vec3 arm = mix(texture(arm_a, uv_a).rgb, texture(arm_a, uv_a2).rgb, swap);
	vec3 albedo = mix(texture(albedo_a, uv_a).rgb, texture(albedo_a, uv_a2).rgb, swap) * tint_a.rgb;
	vec3 normal = mix(texture(normal_a, uv_a).rgb, texture(normal_a, uv_a2).rgb, swap);
	vec3 arm_b_now = texture(arm_b, uv_b).rgb;
	float weight_b = cover(arm_b_now.r, arm.r, texture(mask_noise, world.xz / patch_size).r, amount_b);
	albedo = mix(albedo, texture(albedo_b, uv_b).rgb * tint_b.rgb, weight_b);
	normal = mix(normal, texture(normal_b, uv_b).rgb, weight_b);
	arm = mix(arm, arm_b_now, weight_b);
	vec3 arm_c_now = texture(arm_c, uv_c).rgb;
	float weight_c = cover(arm_c_now.r, arm.r, texture(mask_noise, world.xz / (patch_size * 0.8) + vec2(0.53, 0.19)).r, amount_c);
	albedo = mix(albedo, texture(albedo_c, uv_c).rgb * tint_c.rgb, weight_c);
	normal = mix(normal, texture(normal_c, uv_c).rgb, weight_c);
	arm = mix(arm, arm_c_now, weight_c);
	float broad = texture(mask_noise, world.xz / shade_size + 0.37).r;
	ALBEDO = albedo * (1.0 - shade * smoothstep(0.35, 0.8, broad));
	NORMAL_MAP = normal;
	ROUGHNESS = arm.g;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.5;
}
