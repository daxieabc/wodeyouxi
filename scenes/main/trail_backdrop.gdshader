shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

uniform float cycle : hint_range(0.0, 1.0) = 0.0;
uniform float weather : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D clouds : source_color, filter_nearest, repeat_disable;
uniform float extra_sky = 0.0;
uniform bool still = false;
varying vec4 tint;

// All pivots are in the painted backdrop's 1672 x 941 coordinate system.
float feather(vec2 p, vec2 center, vec2 radius) {
	return 1.0 - smoothstep(0.65, 1.0, length((p - center) / radius));
}

float leaf_breeze(float phase) {
	// Follow the wind at the free end of the pennant. Light air stirs the cloth
	// before it can bend a twig; between stronger breaths the leaves settle.
	float air = sin(3.0 * phase - 1.45) + 0.35 * sin(5.0 * phase - 2.0) + 0.257 * sin(phase);
	return sign(air) * smoothstep(0.38, 1.38, abs(air));
}

vec2 leaf_spray(vec2 p, vec2 joint, vec2 leaves, vec2 radius, float air) {
	vec2 stem = leaves - joint;
	vec2 arm = p - joint;
	float reach = smoothstep(0.0, 1.0, dot(arm, stem) / dot(stem, stem));
	float bend = air * reach * feather(p, leaves, radius);
	// Shift along the gust and turn about the painted petiole, fading to zero at the wood.
	return bend * (vec2(3.4, -0.4) + 0.062 * vec2(-arm.y, arm.x));
}

// Project each bank at a different distance. Wrapping happens in empty sky,
// never on an opaque texel. The painted horizon and tree line stay in place.
vec3 cloud_bank(vec3 base, vec2 p, vec2 origin, float period, float scale,
		float row, float opacity) {
	// Keep the fine cloud steps attached to the moving bank, even on tall screens.
	vec2 local = vec2(mod(p.x - origin.x - weather * period, period), p.y - origin.y);
	vec2 q = (floor(local * 0.5) * 2.0 + 1.0) / scale;
	if (q.y < 0.0 || q.y >= 232.0 || q.x > 1536.0) { return base; }
	vec4 brush = texture(clouds, (q + vec2(0.0, row)) / vec2(1536.0, 1024.0));
	return mix(base, expedition_color(brush.rgb), opacity * smoothstep(0.02, 1.0, brush.a));
}

vec3 sky_light(vec3 col, vec2 p, float height) {
	// Key the sky from the original ink, so drifting clouds pass behind the
	// tent, canopy, flag and perched bird even on a tall window.
	float sky = smoothstep(0.76, 0.85, min(col.b, col.g)) * smoothstep(0.67, 0.77, col.r);
	if (sky < 0.001 || p.y >= 600.0) { return col; }
	vec3 air = col;
	vec2 q = vec2(p.x, height);
	// Keep the centre quiet behind the lettering, without boxing it in.
	float clear = smoothstep(65.0, 400.0, abs(p.x - 836.0));
	air = cloud_bank(air, q, vec2(-93.0, 177.0 + 0.23 * extra_sky), 1840.0, 0.43, 114.0, 0.20 + 0.52 * clear);
	air = cloud_bank(air, q, vec2(964.0, 323.0 + 0.55 * extra_sky), 1590.0, 0.40, 425.0, 0.16 + 0.62 * clear);
	air = cloud_bank(air, q, vec2(14.0, 429.0 + 0.80 * extra_sky), 1170.0, 0.48, 747.0, 0.12 + 0.42 * clear);
	// The lowest wisps disappear into the dawn haze above the sun.
	float haze = smoothstep(100.0, 636.0, abs(p.x - 1063.0));
	air = cloud_bank(air, q, vec2(302.0, 547.0 + extra_sky), 965.0, 0.28, 425.0, 0.08 + 0.35 * haze);
	return mix(col, air, sky);
}

// Soft moving shade over the hills, broken by the shapes in the original
// fields. Near pasture catches a breeze later than the far ridge.
vec3 valley_light(vec3 col, vec2 p, float t) {
	float depth = smoothstep(640.0, 798.0, p.y);
	float ridge = smoothstep(613.0, 653.0, p.y) * (1.0 - smoothstep(775.0, 805.0, p.y));
	float edges = smoothstep(397.0, 538.0, p.x) * (1.0 - smoothstep(1290.0, 1414.0, p.x));
	float angle = p.x * 0.012 - 8.0 * TAU * weather + depth * 1.9;
	float patches = sin(angle + 0.45 * sin(p.y * 0.122 + angle)) + 0.38 * cos(2.0 * angle + p.y * 0.19);
	float sun = smoothstep(-0.72, 0.98, patches);
	vec3 lit = col * mix(vec3(0.865, 0.907, 0.979), vec3(1.064, 1.034, 1.0), sun);
	// Separate the cool, pale river from the darker banks before adding glints.
	if (p.x > 873.0 && p.x < 1087.0 && p.y > 668.0 && p.y < 763.0) {
		float river = smoothstep(0.73, 0.87, col.b) * smoothstep(0.62, 0.73, col.r);
		float band = floor(p.y * 0.71);
		float ripples = sin(p.x * 0.24 + band * 7.53 - t * 6.0) + 0.62 * cos(band * 2.7 + p.x * 0.113 - t * 4.0);
		lit = mix(lit, col * vec3(0.87, 0.954, 1.0) + vec3(0.28, 0.17, 0.079)
			* smoothstep(0.12, 1.43, ripples), river);
	}
	vec3 result = mix(col, lit, ridge * edges);
	float glow = max(0.0, 1.0 - length((p - vec2(1063.0, 633.0)) / vec2(205.0, 95.0)));
	return result + vec3(0.10, 0.062, 0.018) * glow * glow * (0.53 + 0.47 * sin(t - 0.7));
}

vec2 field_breeze(vec2 p, float t) {
	// The break in the hedge at the trail, the paws and the map stay anchored.
	float wave = 3.0 * t - p.x * 0.013;
	float wind = 0.58 * sin(wave) + 0.31 * sin(5.0 * t - p.x * 0.022 + p.y * 0.038)
		+ 0.11 * sin(9.0 * t - p.x * 0.072);
	float blossoms = feather(p, vec2(476.0, 703.0), vec2(40.0, 39.0))
		+ feather(p, vec2(54.0, 711.0), vec2(38.0, 63.0))
		+ feather(p, vec2(551.0, 726.0), vec2(47.0, 38.0))
		+ feather(p, vec2(636.0, 750.0), vec2(66.0, 41.0))
		+ feather(p, vec2(1254.0, 757.0), vec2(87.0, 42.0))
		+ feather(p, vec2(1339.0, 736.0), vec2(48.0, 61.0))
		+ feather(p, vec2(1644.0, 706.0), vec2(33.0, 53.0));
	return vec2(3.55 * wind, 0.86 * wind * wind) * blossoms;
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float height = p.y + UV.y * extra_sky;
	if (extra_sky > 0.0) {
		// Add height through open sky and the straight section of the trunk.
		// Neither the crown above nor the camp below changes aspect ratio.
		float right = smoothstep(860.0, 1280.0, p.x);
		float start = 460.0 * right;
		float span = mix(350.0, 34.0, right);
		p.y = height - extra_sky * clamp((height - start) / (span + extra_sky), 0.0, 1.0);
	}
	float t = TAU * cycle;
	vec2 source = p;

	if (still) {
		source = p;
	} else if (p.x > 1334.0 && p.y < 467.0) {
		// Six exposed sprays on the left side of the crown. Each turns around
		// its own attachment; the silhouette between sprays is the original paint.
		float leading = leaf_breeze(t - 0.045);
		float trailing = leaf_breeze(t - 0.12);
		float sheltered = leaf_breeze(t - 0.19);
		source -= leaf_spray(p, vec2(1503.0, 43.0), vec2(1451.0, 16.0), vec2(50.0, 48.0), leading * 0.74);
		source -= leaf_spray(p, vec2(1633.0, 91.0), vec2(1594.0, 129.0), vec2(54.0, 41.0), sheltered * 0.81);
		source -= leaf_spray(p, vec2(1516.0, 80.0), vec2(1482.0, 87.0), vec2(40.0, 35.0), trailing * 0.82);
		source -= leaf_spray(p, vec2(1443.0, 196.0), vec2(1405.0, 170.0), vec2(65.0, 48.0), leading);
		source -= leaf_spray(p, vec2(1526.0, 223.0), vec2(1507.0, 174.0), vec2(52.0, 55.0), trailing * 0.83);
		source -= leaf_spray(p, vec2(1417.0, 249.0), vec2(1378.0, 270.0), vec2(43.0, 38.0), leading * 0.91);
		source -= leaf_spray(p, vec2(1534.0, 392.0), vec2(1509.0, 354.0), vec2(45.0, 41.0), sheltered * 0.72);
		source -= leaf_spray(p, vec2(1494.0, 410.0), vec2(1458.0, 413.0), vec2(47.0, 49.0), trailing * 0.88);
	} else if (p.x < 136.0 && p.y > 374.0 && p.y < 492.0) {
		source -= leaf_spray(p, vec2(30.0, 474.0), vec2(54.0, 419.0), vec2(59.0, 42.0), leaf_breeze(t) * 0.70);
	} else if (p.x > 289.0 && p.x < 375.0 && p.y > 478.0 && p.y < 585.0) {
		// The paw-print pennant hangs from two fixed loops on the crossbar.
		float hem = smoothstep(483.0, 568.0, p.y);
		float ripple = sin(3.0 * t - hem * 1.45) + 0.35 * sin(5.0 * t - hem * 2.0);
		float cloth = hem * smoothstep(289.0, 296.0, p.x) * (1.0 - smoothstep(362.0, 375.0, p.x))
			* (1.0 - smoothstep(572.0, 585.0, p.y));
		source.x = max(290.0, p.x - cloth * (7.0 * ripple + 1.8 * sin(t)));
		source.y -= cloth * (2.1 * cos(2.0 * t - p.x * 0.065));
	} else if (p.x > 200.0 && p.x < 317.0 && p.y > 375.0 && p.y < 520.0) {
		// Clear sky behind the articulated bird. Keep the post and claws fixed.
		if (p.y < 454.0 || (p.x < 256.0 && (p.y < 470.0 || p.x < 251.0))) {
			source.x += 174.0;
		}
	} else if (p.x > 235.0 && p.x < 313.0 && p.y > 642.0 && p.y < 725.0) {
		float shoulder = feather(p, vec2(274.0, 686.0), vec2(38.0, 38.0));
		source.y += shoulder * (0.8 - 0.8 * cos(6.0 * t + 0.45 * sin(2.0 * t)));
	} else if (p.x > 1486.0 && p.x < 1592.0 && p.y > 665.0 && p.y < 761.0) {
		// Longer rests after exhaling. Only the rib cage rises off the grass.
		float flank = feather(p, vec2(1538.0, 712.0), vec2(49.0, 45.0));
		float breath = 4.0 * t + 0.52 * sin(t) + 0.17 * sin(3.0 * t);
		float lift = max(0.0, 0.46 - 0.54 * cos(breath + 0.28 * (1.0 - cos(breath))));
		source.y += flank * lift * 2.8;
	} else if (p.y > 634.0 && p.y < 805.0) {
		source -= field_breeze(p, t);
	}
	vec2 center_uv = clamp(source * TEXTURE_PIXEL_SIZE, vec2(0.0), vec2(1.0));
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	vec4 painting = pigment;
	if (!still) {
		if (p.y < 600.0) { painting.rgb = sky_light(painting.rgb, p, height); }
		if (p.y > 538.0 && p.y < 805.0 && p.x > 397.0 && p.x < 1414.0) {
			painting.rgb = valley_light(painting.rgb, p, t);
		}
	}
	COLOR = painting * tint;
}
