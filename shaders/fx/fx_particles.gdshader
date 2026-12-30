shader_type particles;
// Particles that a script emits one at a time (GPUParticles3D.emit_particle): it gives each one its
// place and size (the transform), VELOCITY, COLOR and CUSTOM = (seed 0..1, 0, lifetime in s, spin in
// rad/s). Here they drift with gravity, drag and a gentle wander, and CUSTOM.y counts their life from
// 0 to 1, when they end. The draw shaders read the seed, the life and the spin from INSTANCE_CUSTOM.

#include "on_ground.gdshaderinc"

uniform vec3 gravity = vec3(0.0);
// Share of the velocity lost per second.
uniform float drag = 0.0;
// Strength (m/s²) and size of the wander, a slow swirl that differs from place to place.
uniform float wander = 0.0;
uniform float wander_scale = 0.7;
// Turns the particle's Y axis along its velocity (streaks).
uniform bool align_to_velocity = false;
// Nothing sinks below this height.
uniform float floor_height = 0.05;

void start() {
	CUSTOM.y = 0.0;
}

void process() {
	CUSTOM.y += DELTA / max(CUSTOM.z, 0.001);
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY += gravity * DELTA;
	if (wander > 0.0) {
		vec3 p = TRANSFORM[3].xyz * wander_scale;
		float t = TIME * 1.3 + CUSTOM.x * 31.0;
		VELOCITY += vec3(sin(p.z * 1.7 + t), 0.35 * sin(p.x * 1.3 + t * 1.1), cos(p.x * 1.9 - t * 0.9)) * wander * DELTA;
	}
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	float low = floor_height + ground_height(TRANSFORM[3].xz);
	if (TRANSFORM[3].y < low && VELOCITY.y < 0.0) {
		TRANSFORM[3].y = low;
		VELOCITY.y = 0.0;
		VELOCITY.xz *= 0.6;
	}
	if (align_to_velocity && dot(VELOCITY, VELOCITY) > 0.0001) {
		TRANSFORM[1].xyz = normalize(VELOCITY) * length(TRANSFORM[1].xyz);
	}
}
