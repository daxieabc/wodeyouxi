shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/map/painted_weather.gdshaderinc"

uniform int leader : hint_enum("Warrior", "Ranger", "Wizard", "Priest") = 0;
uniform float cycle : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

// Positions refer to each original painting, so the motion follows a cropped texture.
float vignette(vec2 p, vec2 center, vec2 radii) {
	return 1.0 - smoothstep(0.53, 1.0, length((p - center) / radii));
}

float oval(vec2 p, vec2 radii) {
	return 1.0 - smoothstep(0.83, 1.08, length(p / radii));
}

vec2 warrior_wind(vec2 p, float t) {
	vec2 source = p;
	// The shoulder clasp holds the cape; the long exposed hem catches the gust.
	float cape = vignette(p, vec2(633.0, 544.0), vec2(63.0, 104.0)) * smoothstep(439.0, 574.0, p.y);
	float wave = sin(t - p.y * 0.017) + 0.36 * sin(2.0 * t - p.y * 0.026);
	source += cape * vec2(-13.0 * wave, 5.2 * sin(t - p.x * 0.035));
	return source;
}

// Mask, phase and travel for the visible portions of each sky.
vec3 cloud_layer(vec2 p) {
	if (leader == 0 && p.y < 302.0) {
		// The cloud deck sits behind the cape, guard tower and ridgeline.
		float west = (1.0 - smoothstep(252.0, 305.0, p.x)) * (1.0 - smoothstep(170.0, 193.0, p.y));
		float summit = span_mask(p.x, 661.0, 1150.0, 36.0) * span_mask(p.y, 106.0, 264.0, 24.0);
		float east = smoothstep(906.0, 974.0, p.x) * span_mask(p.y, 112.0, 302.0, 20.0);
		east *= 1.0 - smoothstep(239.0, 256.0, p.y) * smoothstep(1150.0, 1290.0, p.x);
		return vec3(max(west, max(summit, east)), cycle, mix(33.0, 58.0, west));
	}
	if (leader == 1 && p.x < 326.0 && p.y < 213.0) {
		float sky = span_mask(p.y, 49.0, 213.0, 18.0) * (1.0 - smoothstep(265.0, 312.0, p.x));
		return vec3(sky, cycle + 0.18, -48.0);
	}
	if (leader == 2 && p.y < 514.0) {
		// Keep stars, the moon and the outline of the reader clear of cloud passes.
		float high = (1.0 - smoothstep(110.0, 124.0, p.y)) * (1.0 - smoothstep(585.0, 650.0, p.x));
		float left = span_mask(p.x, 204.0, 383.0, 23.0) * span_mask(p.y, 166.0, 259.0, 19.0);
		float middle = span_mask(p.x, 591.0, 997.0, 40.0) * span_mask(p.y, 221.0, 361.0, 18.0);
		float low = smoothstep(802.0, 856.0, p.x) * span_mask(p.y, 298.0, 513.0, 23.0);
		return vec3(max(max(high, left), max(middle, low)), cycle + 0.38, 42.0);
	}
	return vec3(0.0);
}

vec3 mountain_pass(vec3 color, vec2 p, float t) {
	if (p.x > 676.0 && p.y > 370.0) {
		// Narrow layers of fog wind through the gaps between the pine ridges.
		float valley = p.y + 0.085 * (p.x - 800.0);
		float far = span_mask(valley, 427.0, 540.0, 52.0);
		float near = span_mask(valley, 539.0, 672.0, 61.0) * smoothstep(865.0, 960.0, p.x);
		float blue = smoothstep(0.07, 0.23, color.b - color.r) * smoothstep(0.42, 0.61, color.b);
		float veil = max(far * mist_bank(p * 1.35, t), near * mist_bank(p, 2.0 * t));
		color = mix(color, vec3(0.87, 0.94, 0.98), 0.28 * blue * veil);
	}
	return color;
}

vec3 sword_glint(vec3 color, vec2 p) {
	// A brief travelling reflection stays inside the bevel of the grounded blade.
	float sweep = fract(cycle + 0.14);
	float band = 1.0 - smoothstep(3.0, 25.0, abs(p.y - mix(445.0, 905.0, sweep * 2.8) + (p.x - 276.0) * 1.5));
	float half_blade = mix(10.7, 2.7, smoothstep(692.0, 881.0, p.y));
	float steel = (1.0 - smoothstep(half_blade - 2.0, half_blade, abs(p.x - 275.0)))
		* smoothstep(493.0, 508.0, p.y) * (1.0 - smoothstep(860.0, 880.0, p.y));
	return mix(color, vec3(1.0, 0.96, 0.78), band * steel * 0.8);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

float swallow(vec2 p, float progress, float wing, float scale, float height) {
	// A pair glides out across the valley the ranger is looking towards.
	vec2 center = vec2(mix(355.0, -26.0, progress), height - 26.0 * sin(progress * PI));
	vec2 q = (p - center) / scale;
	if (abs(q.x) > 13.0 || abs(q.y) > 8.0) { return 0.0; }
	q.x = abs(q.x);
	vec2 joint = vec2(4.2, -1.1 - 2.6 * wing);
	float dist = min(segment_distance(q, vec2(0.0, 0.9), joint),
		segment_distance(q, joint, vec2(10.5, 1.1 - 5.4 * wing)));
	float taper = mix(1.35, 0.4, clamp(q.x / 10.5, 0.0, 1.0));
	return (1.0 - smoothstep(taper - 0.4, taper + 0.4, dist)) * smoothstep(0.04, 0.18, progress);
}

vec2 ranger_wind(vec2 p, float t) {
	vec2 source = p;
	float ponytail = vignette(p, vec2(579.0, 141.0), vec2(42.0, 62.0)) * smoothstep(74.0, 165.0, p.y);
	source.x -= ponytail * (9.8 * sin(t - p.y * 0.014) + 2.8 * sin(2.0 * t));
	source.y += ponytail * 3.6 * sin(t - 0.4);
	// Foreground grasses are rooted below the rock; only their tall tips sway.
	float grass = vignette(p, vec2(95.0, 858.0), vec2(150.0, 95.0)) * (1.0 - smoothstep(845.0, 939.0, p.y));
	source.x -= grass * (7.0 * sin(t - p.x * 0.018) + 2.5 * sin(2.0 * t - p.x * 0.025));
	return source;
}

vec3 valley_weather(vec3 color, vec2 p, float t) {
	if (p.x < 476.0 && p.y > 332.0 && p.y < 545.0) {
		// Only the pale blue water can catch the sun, never the forested banks.
		float lake = smoothstep(0.80, 0.91, color.b) * smoothstep(0.52, 0.65, color.r) * smoothstep(0.03, 0.09, color.b - color.r);
		color += vec3(0.23, 0.19, 0.12) * lake * ripples(p, 2.0 * t);
	}
	if (p.x > 756.0) {
		float canopy = smoothstep(0.09, 0.21, color.g - color.r) * smoothstep(756.0, 841.0, p.x);
		color += vec3(0.112, 0.108, 0.036) * canopy * leaf_light(p, -t);
	}
	return color;
}

vec3 valley_birds(vec3 color, vec2 p, float t) {
	if (p.y < 208.0 && p.x < 350.0) {
		float a = swallow(p, fract(cycle + 0.30), cos(6.0 * t), 1.05, 155.0);
		float b = swallow(p, fract(cycle + 0.19), cos(5.0 * t + 0.7), 0.72, 174.0);
		color = mix(color, vec3(0.29, 0.36, 0.37), max(a, b * 0.8));
	}
	return color;
}

vec2 book_page(vec2 p, float t) {
	float page = vignette(p, vec2(611.0, 401.0), vec2(58.0, 23.0));
	return p + vec2(0.0, page * (2.8 + 2.8 * sin(2.0 * t - p.x * 0.023)));
}

vec3 night_sky(vec3 color, vec2 p, float t) {
	if (p.y < 514.0) {
		if (p.y < 220.0 && ((p.x > 360.0 && p.x < 391.0) || (p.x > 648.0 && p.x < 1345.0))) {
			float star = smoothstep(0.61, 0.76, color.g);
			color *= 1.0 - star * (0.23 + 0.20 * sin(2.0 * t + floor(p.x / 16.0)));
		}
	} else if (p.x > 891.0 && p.y > 601.0 && p.y < 736.0) {
		float water = smoothstep(0.44, 0.55, color.b) * smoothstep(0.19, 0.30, color.b - color.r);
		color += vec3(0.18, 0.29, 0.29) * water * ripples(p, t);
	}
	return color;
}

vec3 starlight(vec3 color, vec2 p, float t) {
	float rise = 0.5 - 0.5 * cos(t);
	// The inscription on the monolith answers the open book.
	float carving = vignette(p, vec2(144.0, 306.0), vec2(68.0, 98.0));
	float gold_ink = smoothstep(0.11, 0.36, color.r - color.b);
	color = mix(color, vec3(1.0, 0.95, 0.68), carving * gold_ink * rise * 0.7);
	if (p.x > 539.0 && p.x < 645.0 && p.y > 305.0 && p.y < 420.0) {
		// A small astrolabe rises from the star charts. Its two arcs follow the book cover's motifs.
		vec2 center = vec2(587.0 + 4.5 * sin(t), 367.0 - 24.0 * rise);
		vec2 q = (p - center) / vec2(1.0, 0.78);
		float r = length(q);
		float angle = atan(q.y, q.x + 0.0001);
		float radius = 17.0 + 4.0 * rise;
		float arc = (1.0 - smoothstep(0.45, 1.4, abs(r - radius))) * smoothstep(-0.5, 0.5, cos(3.0 * angle - t));
		float inner = (1.0 - smoothstep(0.45, 1.3, abs(r - radius + 5.0))) * smoothstep(0.6, 0.87, cos(2.0 * angle + t));
		vec2 d = abs(q) / vec2(10.0, 14.0);
		float star = 1.0 - smoothstep(0.84, 1.03, sqrt(d.x) + sqrt(d.y));
		vec2 orbit = vec2(cos(t), sin(t)) * radius;
		float bead = oval(q - orbit, vec2(2.6));
		float visible = smoothstep(0.01, 0.42, rise);
		float halo = (1.0 - smoothstep(0.0, 37.0, r)) * visible;
		color = mix(color, vec3(0.88, 0.68, 0.39), 0.22 * halo);
		color = mix(color, vec3(1.0, 0.87, 0.56), visible * max(max(arc * 0.9, inner * 0.7), max(star, bead)));
	}
	return color;
}

vec3 garden_bee(vec3 color, vec2 p, float t) {
	float travel = 0.5 - 0.5 * cos(t);
	vec2 center = mix(vec2(64.0, 318.0), vec2(158.0, 299.0), smoothstep(0.07, 0.93, travel));
	float arc = sin(t);
	center += vec2(4.0 * sin(3.0 * t), -31.0 * arc * arc + 2.5 * sin(4.0 * t));
	vec2 q = p - center;
	if (abs(q.x) > 11.0 || abs(q.y) > 10.0) { return color; }
	if (sin(t) < 0.0) { q.x = -q.x; }
	float lift = 1.25 * cos(16.0 * t);
	float wing = oval(q - vec2(-2.0, -3.3 - lift), vec2(3.1, 3.2 + lift));
	color = mix(color, vec3(0.94, 0.92, 0.75), wing * 0.93);
	float body = oval(q, vec2(5.3, 3.5));
	color = mix(color, vec3(0.24, 0.19, 0.13), max(body, oval(q - vec2(4.7, -0.9), vec2(2.4))));
	float amber = oval(q, vec2(4.25, 2.4)) * smoothstep(-0.3, 0.3, cos(q.x * 1.6));
	return mix(color, vec3(0.91, 0.66, 0.28), amber);
}

vec2 garden_wind(vec2 p, float t) {
	vec2 source = p;
	// Two lengths of sun cloth between the arch piers. Each end is tied down.
	float upper = span_mask(p.x, 169.0, 371.0, 80.0) * span_mask(p.y, 63.0, 201.0, 26.0);
	float lower = span_mask(p.x, 127.0, 258.0, 57.0) * span_mask(p.y, 201.0, 315.0, 25.0);
	source.y += (5.7 * upper + 3.6 * lower) * (sin(t - p.x * 0.022) + 0.38 * sin(2.0 * t - p.y * 0.028));
	float cypress = vignette(p, vec2(307.0, 41.0), vec2(43.0, 47.0));
	source.x -= 2.6 * cypress * sin(t + 0.47);
	// Chamomile stems lean from the lip of the pot; the stone bench stays still.
	float daisies = vignette(p, vec2(63.0, 324.0), vec2(171.0, 132.0)) * span_mask(p.y, 222.0, 430.0, 76.0);
	source.x -= daisies * (7.7 * sin(t - p.y * 0.022) + 3.0 * sin(2.0 * t - p.x * 0.023));
	float ivy = vignette(p, vec2(101.0, 69.0), vec2(25.0, 43.0)) * smoothstep(17.0, 85.0, p.y);
	source.x -= ivy * 7.0 * sin(t - p.y * 0.016);
	float tendril = vignette(p, vec2(722.0, 139.0), vec2(66.0, 97.0)) * smoothstep(40.0, 181.0, p.y);
	source.x -= 6.0 * tendril * sin(t - p.y * 0.012 + 0.3);
	float ribbon = vignette(p, vec2(519.0, 493.0), vec2(19.0, 46.0)) * smoothstep(451.0, 511.0, p.y);
	source.x -= ribbon * 4.8 * sin(t - 0.7);
	return source;
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float t = TAU * cycle;
	vec2 source;
	if (leader == 0) {
		source = warrior_wind(p, t);
	} else if (leader == 1) {
		source = ranger_wind(p, t);
	} else if (leader == 2) {
		source = book_page(p, t);
	} else {
		source = garden_wind(p, t);
	}
	vec2 center_uv = source * TEXTURE_PIXEL_SIZE;
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	vec3 color = pigment.rgb;
	vec3 layer = cloud_layer(p);
	if (layer.x > 0.0) {
		vec3 sky = sky_columns(UV.x, TEXTURE_PIXEL_SIZE.x, layer.y, layer.z);
		vec3 a = texture(TEXTURE, vec2(sky.x, UV.y)).rgb;
		vec3 b = texture(TEXTURE, vec2(sky.y, UV.y)).rgb;
		color = mix(color, expedition_color(mix(b, a, sky.z)), layer.x);
	}
	if (leader == 0) {
		color = sword_glint(mountain_pass(color, p, t), p);
	} else if (leader == 1) {
		color = valley_birds(valley_weather(color, p, t), p, t);
	} else if (leader == 2) {
		color = starlight(night_sky(color, p, t), p, t);
	} else {
		if (p.x > 622.0 && p.y < 465.0) {
			float wall = span_mask(p.x, 624.0, 1280.0, 92.0) * (1.0 - smoothstep(265.0, 465.0, p.y));
			color += vec3(0.13, 0.095, 0.041) * wall * (leaf_light(p, t) - 0.38);
		}
		if (p.x < 198.0 && p.y > 244.0 && p.y < 343.0) {
			color = garden_bee(color, p, t);
		}
	}
	COLOR = vec4(color, 1.0) * tint;
}
