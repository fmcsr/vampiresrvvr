shader_type spatial;
// Ground torn open along a line, on a unit quad lying flat (its +y the way it was dragged), or many of them
// in a MultiMesh: a ragged groove of fresh, dark earth with soil pushed up along its sides, lit like the
// ground. front (0..1) is how far along it has got; ghost light can smoulder in it (glow). INSTANCE_CUSTOM.x
// shifts the pattern. It crumbles away with `fade`.
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "on_ground.gdshaderinc"
#include "ground_mark.gdshaderinc"

uniform float front = 1.0;
uniform float fade = 0.0;
uniform float glow = 0.0;
uniform vec4 glow_color : source_color = vec4(0.4, 0.95, 0.75, 1.0);
uniform vec4 earth_color : source_color = vec4(0.17, 0.135, 0.11, 1.0);

varying vec2 world;
varying float v_seed;

void vertex() {
	VERTEX = laid(VERTEX, MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	v_seed = INSTANCE_CUSTOM.x;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float t = 1.0 - UV.y;
	float n = texture(noise, world * 0.5 + v_seed).r;
	float fine = grain(world + v_seed, 1.6);
	float off = abs(x + (n - 0.5) * 0.7) + (fine - 0.5) * 0.35;
	float ends = smoothstep(0.0, 0.12, t + (fine - 0.5) * 0.12) * (1.0 - smoothstep(front - 0.12, front, t + (n - 0.5) * 0.16));
	float groove = (1.0 - smoothstep(0.12, 0.42, off)) * ends;
	float bank = exp(-pow((off - 0.52) * 5.0, 2.0)) * ends * smoothstep(0.35, 0.6, fine + 0.2);
	ALBEDO = mix(earth_color.rgb * (0.7 + 0.8 * fine), earth_color.rgb * 0.35, groove);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	NORMAL = raised(VERTEX, FRONT_FACING ? NORMAL : -NORMAL, (bank * 0.09 - groove * 0.12 + fine * 0.03) * ends);
	EMISSION = glow_color.rgb * glow * pow(groove, 3.0) * smoothstep(0.5, 0.85, n * 0.6 + fine * 0.5) * 0.7;
	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, n * 0.6 + fine * 0.4);
	ALPHA = clamp(max(groove * 0.92, bank * 0.8), 0.0, 1.0) * gone * (1.0 - smoothstep(0.75, 1.0, fade));
	// Most of the disc is bare: skipping it here saves lighting it.
	if (ALPHA < 0.012) {
		discard;
	}
}
