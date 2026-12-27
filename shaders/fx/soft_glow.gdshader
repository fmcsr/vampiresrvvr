shader_type spatial;
// A soft, bright glow on a particle quad that faces the camera, in the particle's COLOR: a flash of
// light that swells and fades, a small mote of light that twinkles, or a glint: four long thin points round
// a small bright heart, turned any way. Additive, so it blooms.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float intensity = 4.0;
uniform float flicker = 0.0;
// 1: swells and fades like a flash; 0: holds its size and fades only at the end, like a mote.
uniform float flash = 1.0;
uniform float glint = 0.0;

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.x;
	float grow = mix(1.0, mix(0.6, 1.3, sqrt(v_life)), flash);
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)) * grow;
	vec2 corner = VERTEX.xy * size;
	vec3 world = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

float point(vec2 q) {
	float left = max(1.0 - q.x, 0.0);
	return left * left * exp(-pow(q.y / (0.045 * left + 0.003), 2.0));
}

void fragment() {
	vec2 from_heart = UV * 2.0 - 1.0;
	float r = length(from_heart);
	float glow = pow(1.0 - smoothstep(0.0, 1.0, r), 2.4);
	if (glint > 0.0) {
		float turn = v_seed * 1.5708;
		vec2 q = abs(mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * from_heart);
		glow = clamp(point(q) + point(q.yx) * 0.8 + exp(-r * r * 90.0) + 0.12 * pow(1.0 - min(r, 1.0), 3.0), 0.0, 1.0);
	}
	float twinkle = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 17.0 + v_seed * 70.0));
	float life_fade = mix(1.0 - smoothstep(0.6, 1.0, v_life), pow(1.0 - v_life, 2.0), flash);
	ALBEDO = COLOR.rgb * intensity * twinkle;
	ALPHA = glow * life_fade * smoothstep(0.0, 0.05, v_life + flash) * COLOR.a;
}
