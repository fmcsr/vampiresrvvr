shader_type spatial;
// The Lindworm (the kit's wyrm shapes; its body in MultiMeshes): plates of black crust with glowing seams over a core of
// molten rock that streams from its head to its tail. A vertex's blue says how molten it is there (0 crust, 1 fire), its
// green how much light gets in. INSTANCE_CUSTOM.r: a seed of its own for every length of the body.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
uniform vec4 crust_color : source_color = vec4(0.105, 0.075, 0.064, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.33, 0.06, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.78, 0.4, 1.0);
uniform float heat = 1.0;

varying vec3 v_local;
varying float v_seed;

void vertex() {
	v_local = VERTEX;
	v_seed = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 at = vec2(v_local.x + v_local.z * 0.6, v_local.y) * 0.8 + v_seed * 3.7;
	float grain = texture(noise, at * 1.2).r;
	float flow = texture(noise, vec2(at.x * 0.7, at.y * 0.55 + TIME * 1.1)).r;
	float seam = 1.0 - smoothstep(0.0, 0.09, texture(cells, at * 0.85 + (grain - 0.5) * 0.16).r);
	float molten = smoothstep(0.4, 0.6, COLOR.b);
	ALBEDO = crust_color.rgb * (0.45 + 1.1 * grain) * mix(0.45, 1.0, COLOR.g);
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
	// Under the plates the light of the core reaches the crust from below.
	float under = (1.0 - COLOR.g) * 0.75;
	vec3 core = mix(glow_color.rgb * 1.5, hot_color.rgb * 3.4, smoothstep(0.38, 0.72, flow));
	vec3 crust = glow_color.rgb * (seam * smoothstep(0.35, 0.75, flow) * 0.9 + under * under * 2.6);
	EMISSION = mix(crust, core, molten) * heat;
}
