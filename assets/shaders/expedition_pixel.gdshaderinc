// Keep the original chromatic family, but group luminance into discrete ramps.
// Cool ink at the foot of each ramp, a warm light at the top.
const vec3 EXP_VALUE = vec3(0.27, 0.60, 0.13);

vec3 expedition_color(vec3 paint) {
	vec3 c = clamp(paint, vec3(0.0), vec3(1.0));
	float value = dot(c, EXP_VALUE);
	float leaf = smoothstep(0.00, 0.16, c.g - c.b) * smoothstep(-0.065, 0.08, c.g - c.r);
	// Short transitions in the ramp keep small pigment variations on a flat
	// wall or sky from flipping an entire shade. The texel stays independent.
	float tone = clamp((value - 0.50) * 1.10 + 0.50, 0.0, 1.0) * 13.0;
	float level = (floor(tone) + smoothstep(0.34, 0.66, fract(tone))) / 13.0;
	vec3 chroma = (c - value) * 1.08;
	chroma += leaf * mix(vec3(-0.045, 0.014, 0.055), vec3(0.048, 0.024, -0.015), level);
	vec3 ramp = mix(vec3(0.075, 0.059, 0.14), vec3(1.0, 0.992, 0.967), level);
	ramp += vec3(-0.013, 0.008, 0.047) * (1.0 - smoothstep(0.10, 0.58, level));
	ramp += chroma * (0.47 + 0.57 * smoothstep(0.02, 0.42, level));
	return clamp(ramp, vec3(0.0), vec3(1.0));
}

// Read neighbours only to decide which side of an edge the current texel
// belongs to. Never average their colours into the original linework.
vec3 expedition_detail(vec3 c, vec3 west, vec3 east, vec3 north, vec3 south) {
	float value = dot(c, EXP_VALUE);
	vec4 side = vec4(dot(west, EXP_VALUE), dot(east, EXP_VALUE), dot(north, EXP_VALUE), dot(south, EXP_VALUE));
	float high = max(max(side.x, side.y), max(side.z, side.w));
	float low = min(min(side.x, side.y), min(side.z, side.w));
	float crease = max(min(side.x, side.y), min(side.z, side.w)) - value;
	if (crease > 0.075 || (high - value > 0.18 && value - low < 0.05)) {
		// A narrow dark stroke, or the inside of a silhouette.
		return expedition_color(c - min(0.115, (high - value) * 0.36));
	}
	if (high - low > 0.14) {
		// Resolve a partially covered boundary to one of its two tones.
		float step_value = (value - low < high - value) ? low : high;
		return expedition_color(c + clamp(step_value - value, -0.085, 0.085));
	}
	return expedition_color(c);
}
