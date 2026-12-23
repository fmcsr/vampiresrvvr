shader_type spatial;
// Slabs of the ground torn up by a blow (the kit's slab shapes in a MultiMesh): each breaks out after its
// delay, tipping up about its hinge at x = 0, and at last sinks back (sink 0..1). On top it's the trodden
// mud it was torn from, beneath it broken, darker earth. INSTANCE_CUSTOM = (delay in s, tilt in radians,
// seed, how hot its root glows). jolt shakes them (an aftershock).
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "eruption.gdshaderinc"

// Set as the shader's defaults (PowerFx).
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float seconds = 0.13;
uniform float sink = 0.0;
uniform float jolt = 0.0;
uniform float heat = 0.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);

varying vec3 world;
varying vec3 v_local;
varying float v_hot;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	float up = breaks_out(age - own.x, seconds);
	float going = smoothstep(own.z * 0.5, own.z * 0.5 + 0.5, sink);
	float angle = own.y * up * (1.0 - 0.7 * going) + jolt * 0.09 * sin(own.z * 40.0 + TIME * 55.0);
	float s = sin(angle);
	float c = cos(angle);
	v_local = VERTEX;
	v_hot = own.w;
	VERTEX.xy = vec2(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c);
	NORMAL.xy = vec2(NORMAL.x * c - NORMAL.y * s, NORMAL.x * s + NORMAL.y * c);
	VERTEX.y += 0.04 * up - 0.12 * step(up, 0.0) - going * (0.35 + abs(own.y)) + jolt * 0.05 * sin(own.z * 70.0 + TIME * 62.0);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float top = smoothstep(0.4, 0.7, COLOR.r);
	float n = texture(noise, v_local.xz * 0.5 + v_local.y * 0.7 + v_hot).r;
	vec3 mud = texture(earth, world.xz / 6.5).rgb;
	vec3 broken = texture(earth, vec2(v_local.x + v_local.z, v_local.y * 1.7) * 0.22 + v_local.xz * 0.1).rgb;
	ALBEDO = mix(broken * vec3(0.62, 0.55, 0.5) * (0.6 + 0.7 * n), mud * vec3(1.0, 0.93, 0.86), top) * COLOR.g;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	// The root and the broken edges glow where the ground is molten.
	float root = 1.0 - smoothstep(0.05, 0.75, v_local.x + (n - 0.5) * 0.9);
	float hot = heat * v_hot * (1.0 - top * 0.75) * root;
	EMISSION = glow_color.rgb * hot * hot * 3.2 + glow_color.rgb * vec3(0.8, 0.3, 0.2) * hot * 0.25;
}
