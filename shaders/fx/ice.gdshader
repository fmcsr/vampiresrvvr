shader_type spatial;
// Crystals that burst out of the ground (the kit's ice clusters, or bone splinters for thorns of shadow, in a
// MultiMesh): dark, glassy bodies with light caught in their edges and flaws, hoarfrost at their feet. Each
// grows after its delay, flashes as it does, and as `shatter` runs from 0 to 1 they break down from the tip.
// INSTANCE_CUSTOM = (delay in s, when it breaks 0..1, seed, 0).
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "eruption.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float seconds = 0.14;
uniform float shatter = 0.0;
uniform vec4 deep_color : source_color = vec4(0.04, 0.1, 0.15, 1.0);
uniform vec4 frost_color : source_color = vec4(0.58, 0.7, 0.8, 1.0);
uniform vec4 light_color : source_color = vec4(0.45, 0.78, 1.0, 1.0);
uniform float light = 1.0;
uniform float hoar = 1.0;

varying vec3 v_local;
varying float v_since;
varying float v_seed;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	v_since = age - own.x;
	v_seed = own.z;
	v_local = VERTEX;
	float up = breaks_out(v_since, seconds);
	float going = smoothstep(own.y * 0.6, own.y * 0.6 + 0.4, shatter);
	VERTEX.y = VERTEX.y * up * (1.0 - going) - 0.1 * step(up, 0.0);
	VERTEX.xz *= mix(0.35, 1.0, up) * (1.0 - 0.55 * going);
}

void fragment() {
	vec3 at = v_local + v_seed * 13.0;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// Flaws inside: read deeper than the surface, along the eye's ray.
	vec3 inward = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	vec3 inside = at + inward * 0.22;
	float flaw = texture(noise, vec2(inside.x + inside.z, inside.y * 0.45) * 0.8).r;
	float fine = texture(noise, vec2(at.x - at.z, at.y) * 1.7).r;
	float height = clamp(v_local.y, 0.0, 1.0);
	float foot = 1.0 - smoothstep(0.02, 0.45, height + (fine - 0.5) * 0.35);
	vec3 up_world = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float frosted = clamp((foot * 0.75 + smoothstep(0.35, 0.9, up_world.y) * 0.45 + smoothstep(0.55, 0.75, fine) * 0.35) * hoar, 0.0, 1.0);
	ALBEDO = mix(deep_color.rgb * (0.6 + 0.9 * flaw), frost_color.rgb * (0.65 + 0.5 * fine), frosted * 0.8);
	ROUGHNESS = mix(0.14, 0.8, frosted);
	SPECULAR = 0.7;
	float born = 1.0 - smoothstep(0.0, 0.45, v_since);
	float veins = smoothstep(0.62, 0.8, flaw);
	EMISSION = light_color.rgb * light * (edge * (0.3 + 1.1 * born) + veins * 0.1 + (0.03 + 0.4 * born * born) * smoothstep(0.2, 1.0, height));
}
