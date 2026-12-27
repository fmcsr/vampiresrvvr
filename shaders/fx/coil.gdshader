shader_type spatial;
// Two ribbons of light wound about the way of something swift (PowerFx.coil()): tight behind it, they open and
// turn on as they age, and fray away. The mesh is a strip (VERTEX.x 0..1 along the way, VERTEX.y -0.5..0.5 across
// the ribbon, VERTEX.z which of the two), bent into place here: from start along way, span m long, wound as far as
// what flies ahead has got (flown, m, at speed m/s; past span it goes on aging).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 start = vec3(0.0);
uniform vec3 way = vec3(0.0, 0.0, -1.0);
uniform float span = 10.0;
uniform float flown = 0.0;
uniform float speed = 48.0;
// How wide the ribbon is and how far from the way, just behind and once it has opened (m); m to a turn.
uniform float width = 0.09;
uniform vec2 radius = vec2(0.08, 0.42);
uniform float pitch = 3.4;
// How long it takes to open and to fray away (s), and how fast it turns on (radians/s).
uniform float opening = 0.3;
uniform float lasting = 0.7;
uniform float turning = 5.0;
uniform float seed = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.66, 0.24, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.94, 0.75, 1.0);
uniform float intensity = 1.3;

varying float v_age;
varying float v_at;

void vertex() {
	float at = VERTEX.x * span;
	float age = (flown - at) / speed;
	float open = smoothstep(0.0, opening, age);
	vec3 side = normalize(cross(way, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, way);
	float angle = at / pitch * 6.2832 + VERTEX.z * 3.1416 + seed * 6.2832 + age * turning;
	vec3 out_way = side * cos(angle) + up * sin(angle);
	vec3 round_way = up * cos(angle) - side * sin(angle);
	float far = mix(radius.x, radius.y, open);
	// (It runs along the winding, its flat side to the way.)
	vec3 along = normalize(way * pitch + round_way * 6.2832 * far);
	vec3 across = normalize(cross(along, out_way));
	vec3 world = start + way * at + out_way * far + across * VERTEX.y * width * (0.5 + 0.8 * open);
	v_age = age;
	v_at = at;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (v_age < 0.0) {
		discard;
	}
	float gone = v_age / lasting;
	float grain = texture(noise, vec2(v_at * 0.09 + seed, UV.y * 0.25 + seed * 3.0)).r * 0.7 + texture(noise, vec2(v_at * 0.35, UV.y * 0.6)).r * 0.3;
	float left = smoothstep(gone * 1.25 - 0.25, gone * 1.25, grain);
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float body = smoothstep(0.0, 0.5, across);
	float core = smoothstep(0.55, 1.0, across);
	float ends = smoothstep(0.0, 0.8, v_at);
	ALBEDO = (color.rgb * body * 0.7 + core_color.rgb * core * (1.0 - gone * 0.7)) * intensity * left * ends * (1.0 - smoothstep(0.75, 1.0, gone));
	ALPHA = 1.0;
}
