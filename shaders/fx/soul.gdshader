shader_type spatial;
// A soul left behind by the dead (the XP they drop): a pale grey-violet wisp facing the camera, a
// glowing core with a flame-like tail that flickers and sways upward, breathing and bobbing as it
// hovers. Additive, so it glows against the dark ground. Each one has its own seed (an instance
// uniform), so no two flicker alike; strength makes bigger souls brighter.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 core_color : source_color = vec3(0.8, 0.77, 0.9);
uniform vec3 grey_color : source_color = vec3(0.55, 0.54, 0.62);
uniform vec3 violet_color : source_color = vec3(0.52, 0.36, 0.88);
uniform float intensity = 1.6;
// How high it bobs (m) and how fast.
uniform float bob = 0.07;
uniform float bob_speed = 2.2;

instance uniform float seed = 0.0;
instance uniform float strength = 1.0;

varying vec2 v_size;

void vertex() {
	v_size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 center = MODEL_MATRIX[3].xyz + vec3(0.0, sin(TIME * bob_speed + seed * 6.283) * bob, 0.0);
	vec2 corner = VERTEX.xy * v_size;
	vec3 world = center + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// -1..1 across, -1 at the bottom to 1 at the top.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float t = TIME + seed * 37.0;
	// The tail rises from the core and sways; noise scrolling upward makes it flicker like a flame.
	float height = clamp((p.y + 0.35) / 1.35, 0.0, 1.0);
	float sway = (texture(noise, vec2(seed * 3.1, t * 0.35)).r - 0.5) * 0.7 * height;
	vec2 flow = vec2(p.x * 0.9 + seed, p.y * 0.8 - t * 1.6);
	float flicker = texture(noise, flow * 0.6).r;
	float detail = texture(noise, flow * 1.7 + vec2(t * 0.2, 0.0)).r;
	float width = 0.6 * pow(1.0 - height, 1.2) * (0.7 + 0.6 * flicker);
	float tail = 1.0 - smoothstep(width * 0.2, width + 0.05, abs(p.x - sway * height));
	tail *= smoothstep(1.0, 0.45, height + (detail - 0.5) * 0.4) * smoothstep(-0.5, -0.2, p.y);
	// The core breathes.
	float breath = 1.0 + 0.08 * sin(t * 3.1);
	vec2 core_offset = (p - vec2(sway * 0.15, -0.32)) / vec2(0.5, 0.55) / breath;
	float core = exp(-dot(core_offset, core_offset) * 1.6);
	float halo = exp(-dot(core_offset, core_offset) * 1.1) * 0.3;
	float shape = clamp(core + tail * (0.35 + 0.65 * detail) + halo, 0.0, 1.0);
	// Grey wisps with violet running through them; the core burns pale.
	vec3 color = mix(grey_color, violet_color, smoothstep(0.3, 0.75, detail + height * 0.25));
	color = mix(color, core_color, smoothstep(0.35, 0.95, core));
	ALBEDO = color * intensity * (0.8 + 0.35 * strength) * (0.9 + 0.2 * flicker);
	// Faded well inside the quad's edges, so its outline never shows.
	float mask = (1.0 - smoothstep(0.55, 0.95, abs(p.x))) * smoothstep(-1.0, -0.7, p.y) * (1.0 - smoothstep(0.7, 1.0, p.y));
	ALPHA = shape * mask;
}
