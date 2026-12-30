shader_type canvas_item;
// Time stands still (StolenTimeFx): the color drains out of the world in a ring that runs out from the hero, and only he and
// the air right around him keep it. middle: where he is on the screen (0..1), radius: how far the ring has come (in screen
// heights), keep: how far his own air reaches.
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform vec2 middle = vec2(0.5);
uniform float aspect = 1.7778;
uniform float radius = 0.0;
uniform float keep = 0.062;
uniform float flash = 0.0;

void fragment() {
	vec2 away = (SCREEN_UV - middle) * vec2(aspect, 1.0);
	float far = length(away);
	float ring = abs(far - radius);
	// The air bends where the ring passes.
	vec2 bend = far > 0.001 ? away / far * (1.0 - smoothstep(0.0, 0.07, ring)) * 0.02 : vec2(0.0);
	vec3 color = texture(screen, SCREEN_UV - bend / vec2(aspect, 1.0)).rgb;
	float drained = 1.0 - smoothstep(radius - 0.03, radius, far);
	float his = 1.0 - smoothstep(keep * 0.75, keep * 1.7, length(away * vec2(1.0, 0.72)));
	float gray = dot(color, vec3(0.32, 0.54, 0.14));
	vec3 cold = pow(vec3(gray), vec3(0.92)) * vec3(0.76, 0.91, 1.1) * 1.08;
	// A little darker toward the corners, so the eye stays with him.
	cold *= 1.0 - 0.45 * smoothstep(0.45, 1.05, far);
	color = mix(color, cold, drained * (1.0 - his));
	color += vec3(0.5, 0.8, 1.0) * (1.0 - smoothstep(0.0, 0.014, ring)) * 0.75 * step(0.001, radius);
	COLOR = vec4(color + vec3(0.75, 0.9, 1.0) * flash, 1.0);
}
