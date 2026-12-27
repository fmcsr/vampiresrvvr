shader_type spatial;
// The ash tree's bark (art/blender/ash_tree.py): charcoal over embers. Deep in its cracks smoulders what's left of the fire,
// most of all at the trunk, and where a limb has been brought back to life light in its color climbs through them.

uniform sampler2D bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Occlusion, roughness, how deep in a crack.
uniform sampler2D bark_ocr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D drift : filter_linear_mipmap, repeat_enable;
uniform float brightness = 1.0;
uniform vec3 coal_color : source_color = vec3(1.0, 0.24, 0.035);
uniform float coal = 1.0;
// How far along the limb (UV2.x) the light has climbed, in its color.
instance uniform vec3 sap_color : source_color = vec3(1.0, 0.5, 0.2);
instance uniform float grown = 0.0;
// Under the mouse.
instance uniform float stirred = 0.0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ocr = texture(bark_ocr, UV).rgb;
	ALBEDO = texture(bark_color, UV).rgb * brightness;
	NORMAL_MAP = texture(bark_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 1.15;
	AO = ocr.r;
	ROUGHNESS = ocr.g;
	SPECULAR = 0.35;
	float along = UV2.x;
	float slow = texture(drift, at.xy * 0.23 + vec2(0.0, -TIME * 0.018)).r;
	float quick = texture(drift, at.xy * 0.9 + vec2(TIME * 0.02, -TIME * 0.09)).r;
	float crack = pow(ocr.b, 1.6);
	// The old fire, near the ground.
	float near = smoothstep(2.6, 0.2, abs(at.y - 0.4));
	vec3 light = coal_color * crack * near * smoothstep(0.42, 0.85, slow) * (0.6 + 0.8 * quick) * coal * 5.0;
	// The new life, brightest where it has just come to.
	float deep = pow(ocr.b, 3.2);
	float lit = smoothstep(0.0, 0.05, grown - along) * step(0.001, grown);
	float head = exp(-pow((grown - along) / 0.06, 2.0)) * step(0.001, grown);
	float pulse = 0.78 + 0.22 * sin(TIME * 1.3 - along * 16.0);
	light += sap_color * deep * (0.9 + 2.6 * quick * quick) * pulse * lit * 3.4;
	light += sap_color * deep * (head * 4.0 + stirred * 1.6);
	EMISSION = light;
}
