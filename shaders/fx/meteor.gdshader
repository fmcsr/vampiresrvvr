shader_type spatial;
// A meteor on its way down (MeteorRainFx, on the kit's rocks): a black crust split by molten seams, white-hot on the side
// it falls with (way, world space).
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform vec3 way = vec3(0.0, -1.0, 0.0);
uniform vec4 crust_color : source_color = vec4(0.09, 0.065, 0.055, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.36, 0.08, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.83, 0.5, 1.0);

varying vec3 v_local;
varying vec3 v_normal;

void vertex() {
	v_local = VERTEX;
	v_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 at = v_local.xz * 0.9 + vec2(v_local.y * 0.7, -v_local.y * 0.5);
	float grain = texture(noise, at * 1.3).r;
	float seam = 1.0 - smoothstep(0.03, 0.26, texture(cells, at * 0.45 + (grain - 0.5) * 0.12).r);
	float ahead = smoothstep(-0.35, 0.95, dot(normalize(v_normal), normalize(way)) + (grain - 0.5) * 0.7);
	float heat = clamp(seam * (0.5 + grain) + ahead * 1.15, 0.0, 1.4);
	ALBEDO = crust_color.rgb * (0.5 + grain);
	ROUGHNESS = 0.9;
	EMISSION = glow_color.rgb * heat * heat * 3.4 + hot_color.rgb * pow(clamp(ahead, 0.0, 1.0), 3.0) * 3.0;
}
