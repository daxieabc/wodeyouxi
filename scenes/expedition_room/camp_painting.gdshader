shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/expedition_room/distant_weather.gdshaderinc"

uniform float phase = 0.0;
uniform int region_id;
uniform vec4 sky;
uniform vec4 valley;
uniform vec4 leaves;
uniform vec4 crown;
uniform vec4 bough;
uniform vec4 haze;
uniform vec4 body;
uniform vec4 detail;
uniform vec4 companion;
uniform vec4 cloth;
uniform vec4 water;
uniform vec4 lamp;
uniform vec4 hanging;
uniform vec2 body_travel;
uniform vec2 detail_travel;
uniform vec2 companion_travel;
uniform vec2 cloth_travel;
uniform bool flame;
uniform int clearing = -1;
varying vec4 paint_tint;

void vertex() {
	paint_tint = COLOR;
}

// A feathered edge pins the painting around the subject while the middle moves.
float oval(vec2 point, vec4 area) {
	vec2 norm = (point - area.xy) / max(area.zw, vec2(0.001));
	return 1.0 - smoothstep(0.14, 1.0, dot(norm, norm));
}

// The cat and dog are both looking into the gap above the hearth.
vec3 passing_butterfly(vec3 ink, vec2 p, float t) {
	vec2 center = vec2(172.0 + 18.0 * sin(t) + 4.5 * sin(3.0 * t),
		93.0 + 11.0 * sin(2.0 * t + 1.1) + 2.1 * cos(7.0 * t));
	vec2 q = p - center;
	q.y += q.x * 0.27 * cos(t);
	q.x = abs(q.x);
	float spread = 0.38 + 1.75 * (0.5 + 0.5 * sin(28.0 * t));
	float upper = oval(q, vec4(spread, -0.9, spread, 1.46));
	float lower = oval(q, vec4(0.66 * spread, 0.66, spread * 0.68, 0.95));
	ink = mix(ink, vec3(0.99, 0.76, 0.32), lower);
	ink = mix(ink, vec3(1.0, 0.94, 0.69), upper);
	return mix(ink, vec3(0.31, 0.23, 0.12), oval(q, vec4(0.0, 0.0, 0.48, 1.54)));
}

void fragment() {
	const vec2 frame = vec2(400.0, 225.0);
	vec2 p = UV * frame;
	float angle = phase * TAU;
	float breath = (sin(3.0 * angle) + 0.16 * sin(6.0 * angle - 0.5)) / 1.16;
	float bend = sin(2.0 * angle - 0.7) * (0.74 + 0.26 * cos(angle));
	vec2 shift = body_travel * oval(p, body) * breath;
	shift += detail_travel * oval(p, detail) * bend;
	shift += companion_travel * oval(p, companion) * sin(3.0 * angle + 1.0);

	// The breeze runs across the folds rather than translating the whole canvas.
	float wind = 0.72 * sin(2.0 * angle - (p.x - cloth.x) * 0.042)
		+ 0.28 * sin(3.0 * angle - (p.x - cloth.x) * 0.07 + 0.9);
	shift += cloth_travel * oval(p, cloth) * wind;

	// The distant crown moves less than a nearby frond. Both follow the
	// tent's wind front, with a little delay along the length of the branch.
	float far_tree = oval(p, crown);
	float near_tree = oval(p, bough);
	if (far_tree + near_tree > 0.0) {
		float gust = 0.72 * sin(2.0 * angle - (p.x - cloth.x) * 0.042 + p.y * 0.017)
			+ 0.28 * sin(5.0 * angle - p.x * 0.08 + p.y * 0.048);
		shift += vec2(0.64, 0.28) * gust * far_tree;
		shift += vec2(1.24, 0.72) * gust * near_tree;
	}

	// Props rotate around their painted cord. The upper beam stays fixed.
	if (hanging.w > 0.0) {
		vec2 arm = p - hanging.xy;
		float edge = (1.0 - smoothstep(0.65, 1.0, abs(arm.x) / hanging.z))
			* smoothstep(0.0, 0.12, arm.y / hanging.w)
			* (1.0 - smoothstep(0.90, 1.15, arm.y / hanging.w));
		shift += vec2(arm.y, -arm.x) * (0.085 * sin(3.0 * angle + 0.5) * edge);
	}

	float wet = oval(p, water);
	float ripple = sin((p.y - water.y) * 1.25 - 3.0 * angle + p.x * 0.09);
	shift += wet * vec2(1.35 * ripple, 0.36 * sin(2.0 * angle + p.x * 0.26));

	float hearth = oval(p, lamp);
	float flicker = 0.57 * sin(13.0 * angle) + 0.28 * sin(19.0 * angle + 1.1)
		+ 0.15 * sin(29.0 * angle - 0.6);
	if (flame) {
		shift += hearth * vec2(0.95 * sin(9.0 * angle + p.y * 0.42), 1.65 * flicker);
	}

	vec2 center_uv = clamp((p - shift) / frame, vec2(0.0), vec2(1.0));
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	vec4 ink = pigment;
	if (sky.z > 0.0) ink.rgb = drifting_clouds(ink.rgb, p, frame, sky, phase, region_id == 2 || haze.z > 0.0);
	// The training plateau is already in shadow. Warm air drifts over its
	// distant cliff edge while the nearer ledge and the tortoise stay still.
	if (haze.z > 0.0) {
		ink.rgb = mix(ink.rgb, valley_light(ink.rgb, p, haze, angle + 1.4, 1), 0.63);
	}
	ink.rgb = valley_light(ink.rgb, p, valley, angle, region_id);
	if (region_id == 0) ink.rgb = floating_leaves(ink.rgb, p, leaves, phase, 1.0);
	ink.rgb *= 1.0 + 0.055 * wet * ripple;
	if (clearing == 0 && p.x > 142.0 && p.x < 202.0 && p.y > 75.0 && p.y < 111.0) {
		ink.rgb = passing_butterfly(ink.rgb, p, angle);
	} else if (region_id == 1 && wet > 0.0) {
		float glint = smoothstep(0.89, 1.0, ripple) * pow(max(0.0, sin(p.x * 0.46 + angle * 2.0)), 4.0);
		ink.rgb = mix(ink.rgb, vec3(0.95, 0.99, 0.91), 0.55 * glint * wet);
	} else if (clearing == 2 && p.x > 226.0 && p.x < 309.0 && p.y > 86.0 && p.y < 148.0) {
		// A few fireflies rise from the cool moss at the foot of the owl's perch.
		for (int i = 0; i < 4; i++) {
			float n = float(i);
			float twinkle = 0.5 + 0.5 * sin(2.0 * angle + 2.76 * n);
			vec2 center = vec2(245.0 + n * 15.0 + 9.0 * cos(angle + 1.8 * n),
				121.0 + 11.0 * sin(2.0 * angle + n * 2.4) + 5.0 * sin(3.0 * angle));
			float d = length(p - center);
			float glow = 0.34 * (1.0 - smoothstep(0.0, 4.0, d)) + 0.66 * (1.0 - smoothstep(0.3, 1.0, d));
			ink.rgb = mix(ink.rgb, vec3(1.0, 0.94, 0.54), glow * twinkle);
		}
	}
	float warm = smoothstep(0.03, 0.34, ink.r - ink.b);
	ink.rgb *= 1.0 + warm * hearth * (flame ? 0.23 : 0.12) * flicker;
	if (flame && abs(p.x - lamp.x) < 14.0 && p.y <= lamp.y && p.y > lamp.y - 28.0) {
		for (int i = 0; i < 3; i++) {
			float n = float(i);
			float rise = fract(phase * 6.0 + n / 3.0);
			vec2 spark = lamp.xy + vec2((n - 1.0) * 2.4 + 4.0 * sin(rise * 4.0 + n),
				-2.0 - rise * (13.0 + 4.0 * n));
			float ember = 1.0 - smoothstep(0.28, 0.65, length(p - spark));
			ink.rgb = mix(ink.rgb, vec3(1.0, 0.70, 0.35), ember * sin(PI * rise) * 0.80);
		}
	}
	COLOR = ink * paint_tint;
}
