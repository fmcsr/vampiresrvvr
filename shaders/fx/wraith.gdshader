shader_type spatial;
// A spirit's face in the air (War Cry's roaring skull, 1 m tall in its own space, looking along +Z): smoke
// that holds the shape of bone, lit from below by the fury it comes out of, black in its sockets and jaws
// but for a coal deep in each eye, its crown already streaming away. show brings it in and dissolve (0..1)
// tears it off upward. The vertex colors' green is occlusion. Premultiplied: it darkens as well as shines.
render_mode unshaded, blend_premul_alpha, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(0.62, 0.12, 0.07, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.46, 0.24, 1.0);
uniform vec4 deep_color : source_color = vec4(0.045, 0.012, 0.01, 1.0);
uniform float intensity = 1.0;
uniform float show = 1.0;
uniform float dissolve = 0.0;
// Where its eyes burn (mirrored across), and how brightly.
uniform vec2 eye = vec2(0.158, 0.035);
uniform float eyes = 1.0;

varying vec3 v_local;
varying vec3 v_normal;

void vertex() {
	v_local = VERTEX;
	v_normal = NORMAL;
	float curl = textureLod(noise, VERTEX.xy * 0.5 + TIME * 0.35, 0.0).r - 0.5;
	float crown = smoothstep(-0.1, 0.5, VERTEX.y);
	VERTEX += NORMAL * curl * (0.03 + 0.2 * dissolve) + vec3(0.0, 0.35, -0.3) * crown * dissolve * (0.6 + 2.0 * curl);
}

void fragment() {
	float n = texture(noise, v_local.xy * 0.7 + vec2(0.0, -TIME * 0.7)).r;
	float fine = texture(noise, v_local.zy * 1.9 + vec2(TIME * 0.4, -TIME * 1.1)).r;
	float smoke = n * 0.6 + fine * 0.4;
	float keep = smoothstep(dissolve * 1.15 - 0.14, dissolve * 1.15 + 0.03, smoke - v_local.y * 0.3 * smoothstep(0.0, 0.2, dissolve) + 0.05);
	vec3 bone = normalize(v_normal);
	float hollow = 1.0 - smoothstep(0.2, 0.72, COLOR.g);
	// The fury's light from under it: jaws, cheekbones and brows catch it, the crown is lost in the dark.
	float under = clamp(dot(bone, normalize(vec3(0.0, -0.7, 0.72))) * 0.5 + 0.5, 0.0, 1.0);
	float lit = pow(under, 4.5) * (1.0 - 0.96 * hollow) * (0.25 + 1.05 * fine);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * (0.3 + 0.7 * n);
	vec3 light = mix(color.rgb, hot_color.rgb, under * under * (1.0 - hollow) * 0.6) * lit * 0.85 + color.rgb * edge * 0.22;
	float coal = length(vec2(abs(v_local.x), v_local.y) - eye) / 0.036;
	light += vec3(1.0, 0.36, 0.1) * exp(-coal * coal) * eyes * 0.75 * step(0.0, v_local.z);
	float crown = smoothstep(0.08, 0.46, v_local.y + (n - 0.5) * 0.5);
	// Smoke drifts up through it, thin in places.
	float drift = texture(noise, vec2(v_local.x * 1.3 + v_local.z, v_local.y * 0.55 - TIME * 0.9)).r;
	float body = keep * show * (1.0 - 0.85 * crown) * mix(0.5, 1.0, smoothstep(0.32, 0.6, drift));
	ALBEDO = (light * intensity + deep_color.rgb * (0.4 + 0.9 * smoke)) * body;
	ALPHA = body * clamp(0.4 + 0.42 * hollow + 0.25 * (smoke - 0.5), 0.0, 1.0);
}
