// Shared by the pieces that burst out of the ground (slab, ice): how far out a piece is, `since` seconds
// after its turn came, taking `seconds`: 0 to 1, past it a little and back.
float breaks_out(float since, float seconds) {
	float t = clamp(since / max(seconds, 0.001), 0.0, 1.0) - 1.0;
	return since <= 0.0 ? 0.0 : 1.0 + 2.1 * t * t * t + 1.1 * t * t;
}
