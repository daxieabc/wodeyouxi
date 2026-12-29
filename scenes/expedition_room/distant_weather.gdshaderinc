// Same artwork, sampled linearly only for the subpixel motion of distant clouds.
uniform sampler2D sky_painting : source_color, filter_nearest, repeat_disable;

// Rects are left, top, right, bottom in the original picture's reference frame.
// Only the small openings in each painting take extra texture samples.
float opening(vec2 p, vec4 bounds) {
	vec2 d = min(p - bounds.xy, bounds.zw - p);
	return smoothstep(0.0, 4.0, min(d.x, d.y));
}

float sky_paint(vec3 paint, bool twilight) {
	// Leave window frames, stone, foliage, and dark outlines in place.
	float blue = smoothstep(-0.15, -0.045, paint.b - paint.r);
	float clear = twilight ? smoothstep(0.49, 0.65, paint.b) * smoothstep(0.39, 0.53, paint.g)
		: smoothstep(0.62, 0.79, paint.b) * smoothstep(0.56, 0.69, paint.g);
	// The warm rims of the cumulus are nearly ivory. Keep them attached to
	// the cooler cloud bodies so they cannot leave a stationary outline.
	float ivory = smoothstep(0.80, 0.89, paint.g) * smoothstep(0.67, 0.75, paint.b);
	return max(blue * clear, ivory);
}

vec3 drifting_clouds(vec3 ink, vec2 p, vec2 frame, vec4 bounds, float clock, bool twilight) {
	float edge = opening(p, bounds);
	if (edge <= 0.0) return ink;
	float air = sky_paint(ink, twilight);
	if (air <= 0.0) return ink;

	// Two offset passes carry the painted highlights downwind. Each resets
	// while fully transparent, so the clouds never reverse or jump at the seam.
	float phase_a = fract(clock + 0.24 + 0.027 * sin(p.y * 0.12));
	float phase_b = fract(phase_a + 0.5);
	float share = 0.5 - 0.5 * cos(TAU * phase_a);
	float run = min((bounds.z - bounds.x) * 0.24, frame.x * 0.034);
	vec2 a = p - vec2((phase_a - 0.5) * run, 0.0);
	vec2 b = p - vec2((phase_b - 0.5) * run, 0.0);
	vec3 cloud_a = texture(sky_painting, a / frame).rgb;
	vec3 cloud_b = texture(sky_painting, b / frame).rgb;
	cloud_a = mix(ink, expedition_color(cloud_a), sky_paint(cloud_a, twilight) * opening(a, bounds));
	cloud_b = mix(ink, expedition_color(cloud_b), sky_paint(cloud_b, twilight) * opening(b, bounds));
	return mix(ink, mix(cloud_b, cloud_a, share), edge * air);
}

// Moving pools of sunlight, or cool mist among the ruins. Light travels at
// two depths, along the same wind direction as the clouds above.
vec3 valley_light(vec3 ink, vec2 p, vec4 bounds, float angle, int region) {
	float edge = opening(p, bounds);
	if (edge <= 0.0) return ink;
	vec2 q = (p - bounds.xy) / (bounds.zw - bounds.xy);
	float sweep = q.x + q.y * (region == 0 ? 0.44 : 0.23);
	float light = sin(5.8 * sweep - angle + 0.6 * sin(4.2 * q.y))
		+ 0.43 * sin(12.7 * sweep - angle * 2.0 + 1.8);
	if (region == 2) {
		float level = 0.64 + 0.09 * sin(5.2 * q.x - angle) + 0.05 * sin(13.6 * q.x - 2.0 * angle);
		float veil = 1.0 - smoothstep(0.0, 0.32, abs(q.y - level));
		ink = mix(ink, vec3(0.79, 0.78, 0.94), edge * veil * (0.13 + 0.083 * light));
		return ink * (1.0 + edge * 0.067 * light);
	}
	vec3 sun = region == 0 ? vec3(1.0, 0.94, 0.59) : vec3(1.0, 0.82, 0.57);
	float beam = smoothstep(0.24, 1.35, light);
	return ink * (1.0 + edge * light * 0.083) + sun * (edge * beam * 0.065);
}

// Each leaf emerges between branches, turns edge-on and settles behind foliage.
vec3 floating_leaves(vec3 ink, vec2 p, vec4 bounds, float clock, float scale) {
	float edge = opening(p, bounds);
	if (edge <= 0.0) return ink;
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float age = fract(clock * (i == 1 ? 1.0 : 2.0) + 0.37 * n);
		float turn = age * TAU + n * 3.2;
		vec2 local = vec2(0.14 + n * 0.215 + age * 0.25 + sin(2.0 * turn) * 0.096,
			age + 0.036 * sin(3.0 * turn));
		vec2 d = (p - mix(bounds.xy, bounds.zw, local)) / scale;
		d.y += d.x * 0.47 * cos(2.0 * turn);
		d.x /= 0.56 + 1.04 * abs(sin(2.0 * turn));
		float leaf = 1.0 - smoothstep(0.21, 1.06, dot(d, d));
		vec3 hue = mix(vec3(0.59, 0.71, 0.29), vec3(1.0, 0.86, 0.46), 0.5 + 0.5 * cos(turn * 2.0));
		ink = mix(ink, hue, leaf * edge * sin(age * PI));
	}
	return ink;
}
