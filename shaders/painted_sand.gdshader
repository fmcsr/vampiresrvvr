shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// Hand-painted sand for the new art style (docs/art/style-guide.md): soft blobs of warm color like
// broad brush work, wind ripples with a light crest and a shadowed trough, and a scatter of dark
// pebbles. Worked out in world space, so the ground never repeats. Close to the SAND palette
// in art/blender/painted.py, a little calmer over the large ground.

uniform vec3 dark : source_color = vec3(0.72, 0.5, 0.3);
uniform vec3 mid : source_color = vec3(0.84, 0.63, 0.4);
uniform vec3 light : source_color = vec3(0.95, 0.8, 0.56);
// Tint of the troughs, pebbles and anything in shadow.
uniform vec3 shadow : source_color = vec3(0.55, 0.38, 0.55);
// A seamless noise texture (the scene sets it).
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// How large the color blobs are (m per noise tile) and how far apart the ripples are (m).
uniform float blob_size = 40.0;
uniform float ripple_spacing = 1.35;
uniform float ripple_strength = 1.0;
uniform float pebbles = 1.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 palette(float t) {
	// The same three-stop ramp as the baked sand: dark to mid to light.
	vec3 low = mix(dark, mid, smoothstep(0.22, 0.5, t));
	return mix(low, light, smoothstep(0.5, 0.8, t));
}

void fragment() {
	vec2 p = world_position.xz;
	float blobs = texture(noise, p / blob_size).r;
	vec3 color = palette(blobs);
	// Ripples run across the wind, bent by a slow noise so they never line up for long.
	float bend = texture(noise, p / 37.0 + vec2(0.31, 0.77)).r * 9.0;
	float wave = sin(p.y * TAU / ripple_spacing + bend) * 0.5 + 0.5;
	vec3 crest = mix(vec3(0.92, 0.88, 0.92), vec3(1.0), smoothstep(0.0, 0.7, wave));
	color *= mix(vec3(1.0), crest, ripple_strength);
	// Pebbles: small dark specks where a fine noise peaks.
	float speck = smoothstep(0.84, 0.88, texture(noise, p / 1.7 + vec2(0.53, 0.19)).r);
	color = mix(color, color * shadow, speck * 0.7 * pebbles);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
