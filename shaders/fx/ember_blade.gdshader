shader_type spatial;
// War Cry on the weapon in hand (its material_overlay): steel hot from the forge. The glow runs up it from the hilt
// as `heat` goes from 0 to 1, hottest along its edges, beats slowly, and dark scales of cinder drift over it.
// Every weapon stands on its grip along +Y (art/blender/weapons.py), so the grip itself stays cold.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float heat = 0.0;
uniform vec4 hot_color : source_color = vec4(1.0, 0.62, 0.24, 1.0);
uniform vec4 cold_color : source_color = vec4(0.9, 0.13, 0.03, 1.0);
// Where the glow starts (m up from the middle of the grip), and how far up the longest weapon goes.
uniform float hilt = 0.09;
uniform float reach = 1.5;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	VERTEX += NORMAL * 0.004;
}

void fragment() {
	float up = max(v_local.y - hilt, 0.0) / reach;
	float there = smoothstep(0.0, 0.05, v_local.y - hilt) * smoothstep(0.0, 0.12, heat * 1.15 - up);
	float cinder = texture(noise, vec2(v_local.x + v_local.z, v_local.y * 0.7 - TIME * 0.12) * 1.3).r;
	float fine = texture(noise, vec2(v_local.x - v_local.z, v_local.y - TIME * 0.3) * 3.1).r;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float beat = 0.88 + 0.12 * sin(TIME * 7.0 + v_local.y * 4.0);
	float glow = clamp(smoothstep(0.3, 0.72, cinder * 0.6 + fine * 0.45) + rim * 0.8, 0.0, 1.4) * beat;
	// The front of the heat is white hot as it runs up.
	float front = there * (1.0 - smoothstep(0.0, 0.3, heat * 1.15 - up)) * step(heat, 0.999);
	ALBEDO = mix(cold_color.rgb, hot_color.rgb, clamp(glow * 0.8 + front, 0.0, 1.0)) * (0.35 + 1.5 * glow * glow + 2.0 * front);
	ALPHA = there * clamp(0.25 + glow, 0.0, 1.0);
}
