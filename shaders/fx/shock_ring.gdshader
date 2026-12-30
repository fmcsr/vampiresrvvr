shader_type spatial;
// A blast's pressure front on a flat disc (Fx.flat_mesh): a band at `radius` (m) that bends the scene behind
// it outward, with a breath of `color` on its edge. It is no clean circle: it runs ahead and lags behind, and
// thins out in places. The script grows `radius` and fades `amount`.
// Drawn before the other effects (a lower render priority), as it redraws the scene behind it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "on_ground.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float radius = 1.0;
uniform float width = 0.8;
uniform float strength = 0.02;
uniform float amount = 1.0;
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.55, 1.0);
uniform float brightness = 0.5;
// How far the front strays from a circle (share of the radius).
uniform float ragged = 0.16;

varying vec2 local;
varying vec2 place;

void vertex() {
	local = VERTEX.xz;
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	place = MODEL_MATRIX[3].xz;
}

void fragment() {
	float r = length(local);
	vec2 way = r > 0.001 ? local / r : vec2(0.0, -1.0);
	float lobe = texture(noise, way * 0.42 + place * 0.13).r - 0.5;
	float curl = texture(noise, way * 1.3 + vec2(r * 0.06, place.x)).r;
	float across = (r - radius * (1.0 + lobe * ragged * 2.4)) / width;
	float band = 1.0 - smoothstep(0.0, 1.0, abs(across));
	if (band * amount < 0.004) {
		discard;
	}
	vec3 center_view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec4 center_clip = PROJECTION_MATRIX * vec4(center_view, 1.0);
	vec2 center_uv = center_clip.xy / center_clip.w * 0.5 + 0.5;
	vec2 away = SCREEN_UV - center_uv;
	vec2 outward = length(away) > 0.0001 ? normalize(away) : vec2(0.0);
	vec3 scene = textureLod(screen_texture, SCREEN_UV - outward * strength * band * amount * (0.6 + 0.8 * curl), 0.0).rgb;
	float edge = exp(-across * across * 9.0) * smoothstep(0.38, 0.75, curl);
	ALBEDO = scene * (1.0 + 0.25 * band * amount) + color.rgb * brightness * edge * amount;
	ALPHA = band * amount;
}
