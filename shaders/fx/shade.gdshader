shader_type spatial;
// A shadow the hero leaves behind (Shadow Dash): his shape, black, with violet light in its edges, that
// frays upward into smoke as `dissolve` goes from 0 to 1.
render_mode blend_mix, unshaded, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float dissolve = 0.0;
uniform vec4 body_color : source_color = vec4(0.012, 0.007, 0.022, 1.0);
uniform vec4 color : source_color = vec4(0.5, 0.24, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float opacity = 0.85;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float curl = textureLod(noise, world.xz * 0.35 + vec2(world.y * 0.4, 0.0), 0.0).r - 0.5;
	VERTEX += NORMAL * (0.015 + dissolve * 0.09);
	VERTEX.x += curl * dissolve * 0.9;
	VERTEX.y += dissolve * dissolve * 0.35;
}

void fragment() {
	float n = texture(noise, vec2(world.x + world.z, world.y - TIME * 0.5) * 0.5).r;
	float fine = texture(noise, vec2(world.x - world.z, world.y - TIME * 0.7) * 1.4).r;
	float keep = n * 0.6 + fine * 0.4;
	float line = dissolve * 0.85;
	float alpha = smoothstep(line - 0.02, line + 0.1, keep + 0.12);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float burning = (1.0 - smoothstep(0.0, 0.14, abs(keep + 0.08 - line))) * step(0.02, dissolve);
	ALBEDO = body_color.rgb + color.rgb * intensity * (edge * 0.9 + burning * 0.7);
	ALPHA = alpha * opacity * (1.0 - smoothstep(0.75, 1.0, dissolve));
}
