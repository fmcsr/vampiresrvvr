shader_type particles;
// Solid pieces a script throws one at a time (GPUParticles3D.emit_particle), like fx_particles but with a
// body: each one turns about an axis of its own as it flies, bounces where it hits the ground, rolls to a
// stop and lies there. The script gives each its place, turn and size (the transform), VELOCITY, COLOR and
// CUSTOM = (seed 0..1, 0, lifetime in s, spin in rad/s); CUSTOM.y counts its life from 0 to 1, when it ends.

#include "on_ground.gdshaderinc"

uniform vec3 gravity = vec3(0.0, -16.0, 0.0);
// Share of the velocity lost per second in the air, and kept in a bounce.
uniform float drag = 0.15;
uniform float bounce = 0.32;
uniform float floor_height = 0.02;
// How high above the ground its middle lies at rest, as a share of its size.
uniform float rest = 0.2;

mat3 turned(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	vec3 a = axis * (1.0 - c);
	return mat3(vec3(a.x * axis.x + c, a.x * axis.y + s * axis.z, a.x * axis.z - s * axis.y),
			vec3(a.y * axis.x - s * axis.z, a.y * axis.y + c, a.y * axis.z + s * axis.x),
			vec3(a.z * axis.x + s * axis.y, a.z * axis.y - s * axis.x, a.z * axis.z + c));
}

void start() {
	CUSTOM.y = 0.0;
}

void process() {
	CUSTOM.y += DELTA / max(CUSTOM.z, 0.001);
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY += gravity * DELTA;
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	float low = floor_height + ground_height(TRANSFORM[3].xz) + length(TRANSFORM[0].xyz) * rest;
	if (TRANSFORM[3].y < low && VELOCITY.y < 0.0) {
		TRANSFORM[3].y = low;
		VELOCITY.y = VELOCITY.y < -1.6 ? -VELOCITY.y * bounce : 0.0;
		VELOCITY.xz *= 0.6;
		CUSTOM.w *= 0.5;
	}
	if (TRANSFORM[3].y < low + 0.02 && abs(VELOCITY.y) < 0.6) {
		VELOCITY.xz *= max(1.0 - 7.0 * DELTA, 0.0);
		CUSTOM.w *= max(1.0 - 9.0 * DELTA, 0.0);
	}
	vec3 axis = normalize(vec3(sin(CUSTOM.x * 91.0), 0.35 * cos(CUSTOM.x * 47.0), cos(CUSTOM.x * 91.0)));
	mat3 turn = turned(axis, CUSTOM.w * DELTA);
	TRANSFORM[0].xyz = turn * TRANSFORM[0].xyz;
	TRANSFORM[1].xyz = turn * TRANSFORM[1].xyz;
	TRANSFORM[2].xyz = turn * TRANSFORM[2].xyz;
}
