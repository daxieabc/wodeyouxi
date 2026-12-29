// Brushwork in the source painting's pixel grid. The caller masks each layer
// to its own sky, water or ground, independently of the viewport's cover crop.
float span_mask(float x, float start, float end, float feather) {
	return smoothstep(start, start + feather, x) * (1.0 - smoothstep(end - feather, end, x));
}

// Two overlapping passes carry the cloud paint in one direction. Each pass
// winds back while invisible. Mirror the margin so new sky enters at the edge.
vec3 sky_columns(float x, float pixel_width, float phase, float travel) {
	float a = fract(phase);
	float b = fract(phase + 0.5);
	vec2 u = vec2(x) - (vec2(a, b) - 0.5) * travel * pixel_width;
	u = 1.0 - abs(1.0 - abs(u));
	return vec3(u, smoothstep(0.02, 0.48, min(a, 1.0 - a)));
}

// Thin strokes travel in short groups. The crest leads the darker trough.
float ripples(vec2 p, float t) {
	vec2 q = floor(p / vec2(4.0, 2.5));
	float train = sin(q.x * 0.21 + sin(q.y * 1.31) * 4.0 - 2.0 * t);
	float edge = sin(q.y * 2.3 + q.x * 0.14 - 3.0 * t + train);
	return smoothstep(0.18, 0.93, train) * (smoothstep(0.48, 0.96, edge) - 0.26);
}

// Broken sunlight through a canopy. A broad swath and small gaps travel at
// different rates, leaving the silhouette and painted texture in place.
float leaf_light(vec2 p, float t) {
	vec2 q = floor(p / 4.0) * 4.0;
	float ray = q.x * 0.025 + q.y * 0.039 - t;
	float penumbra = sin(ray + sin(q.y * 0.07 - t));
	float leaves = sin(q.y * 0.14 - q.x * 0.066 + 2.0 * t)
		+ sin(q.x * 0.095 + q.y * 0.081 - 3.0 * t);
	return smoothstep(0.36, 1.44, penumbra + 0.45 * leaves);
}

float mist_bank(vec2 p, float t) {
	vec2 q = floor(p / 3.0);
	float rise = sin(q.x * 0.064 - t + sin(q.y * 0.33)) + 0.5 * cos(q.y * 0.41 + q.x * 0.085 - 2.0 * t);
	return smoothstep(-0.4, 1.4, rise + 0.22 * sin(q.x * 0.23 - 3.0 * t + q.y * 0.52));
}
