shader_type spatial;
// A shockwave on a flat disc (Fx.flat_mesh): a band at `radius` (m) that bends the scene behind it
// outward, with a thin bright edge in `color`. The script grows `radius` and fades `amount`.
// Drawn before the other effects (a lower render priority), as it redraws the scene behind it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float radius = 1.0;
uniform float width = 0.8;
uniform float strength = 0.02;
uniform float amount = 1.0;
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.55, 1.0);
uniform float brightness = 0.5;

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

void fragment() {
	float r = length(local);
	float across = (r - radius) / width;
	float band = 1.0 - smoothstep(0.0, 1.0, abs(across));
	vec3 center_view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec4 center_clip = PROJECTION_MATRIX * vec4(center_view, 1.0);
	vec2 center_uv = center_clip.xy / center_clip.w * 0.5 + 0.5;
	vec2 away = SCREEN_UV - center_uv;
	vec2 outward = length(away) > 0.0001 ? normalize(away) : vec2(0.0);
	vec3 scene = textureLod(screen_texture, SCREEN_UV - outward * strength * band * amount, 0.0).rgb;
	float edge = exp(-across * across * 9.0);
	ALBEDO = scene + color.rgb * brightness * edge * amount;
	ALPHA = band * amount;
}
