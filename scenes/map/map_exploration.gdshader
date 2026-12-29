shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/map/painted_weather.gdshaderinc"
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

uniform float scenery_phase = -1.0;
uniform int scenery_chapter = 0;

uniform vec2 view_size = vec2(1280.0, 720.0);
uniform vec2 graph_origin = vec2(0.0);
uniform int node_count = 0;
uniform vec2 visited_nodes[32];
uniform int edge_count = 0;
uniform vec4 visited_edges[32];
uniform vec4 shade_color : source_color = vec4(0.45, 0.47, 0.42, 1.0);
uniform float saturation = 0.48;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	float along = clamp(dot(p - a, v) / max(dot(v, v), 0.001), 0.0, 1.0);
	return length(p - (a + along * v));
}

vec3 brook(vec3 color, vec2 p, float t) {
	// The vertical broken streaks belong to the four little falls. Quiet,
	// nearly horizontal ripples continue downstream around the rocks.
	float falls = p.x < 220.0 ? span_mask(p.y, 355.0, 418.0, 8.0) :
		max(span_mask(p.y, 62.0, 139.0, 8.0), max(span_mask(p.y, 199.0, 267.0, 8.0), span_mask(p.y, 594.0, 658.0, 8.0)));
	vec2 q = floor(p / vec2(3.5, 3.0));
	float jets = sin(q.y * 0.59 + 2.8 * sin(q.x * 1.9) - 19.0 * t);
	float foam = smoothstep(0.13, 0.91, jets) * (0.74 + 0.25 * cos(q.x * 1.7)) - 0.21;
	return color + vec3(0.36, 0.31, 0.27) * mix(ripples(p, 2.0 * t), foam, falls);
}

vec3 scenery(vec2 p, vec3 color) {
	if (scenery_phase < 0.0 || (p.x > 234.0 && p.x < 1416.0)) { return color; }
	float t = TAU * scenery_phase;
	// The chart paper, carved frame and coastlines keep their original pixels.
	float blue = smoothstep(0.12, 0.20, min(color.b, color.g) - color.r) * smoothstep(0.46, 0.61, color.g);
	if (scenery_chapter == 0) {
		color = mix(color, brook(color, p, t), blue);
	} else {
		float waterline = scenery_chapter == 1 ? (p.x < 234.0 ? 524.0 : 164.0) : (p.x < 234.0 ? 136.0 : 261.0);
		if (p.y > waterline) {
			color += vec3(0.28, 0.24, 0.19) * blue * ripples(p, t);
		}
	}
	float foliage = smoothstep(0.14, 0.29, color.g - color.b) * smoothstep(-0.03, 0.042, color.g - color.r);
	color += foliage * vec3(0.17, 0.13, 0.052) * (leaf_light(p, 2.0 * t) - 0.32);
	return color;
}

void fragment() {
	// The map is printed between two illustrated margins. Keep its paper,
	// exploration mask and annotation contrast independent of the scenery.
	float margin = 1.0 - smoothstep(0.135, 0.17, min(UV.x, 1.0 - UV.x));
	vec2 uv = UV;
	vec4 source = texture(TEXTURE, uv);
	vec2 art = uv * vec2(1672.0, 941.0);
	vec3 paint = source.rgb;
	if (margin > 0.0) {
		vec2 center_uv = uv;
#include "res://assets/shaders/expedition_sample.gdshaderinc"
		paint = pigment.rgb;
	}
	if (scenery_phase >= 0.0 && scenery_chapter > 0 && art.x > 1431.0 && art.y < 216.0) {
		float sky_mask = scenery_chapter == 1 ?
			smoothstep(1431.0, 1474.0, art.x) * (1.0 - smoothstep(81.0, 103.0, art.y)) :
			span_mask(art.x, 1454.0, 1541.0, 16.0) * span_mask(art.y, 141.0, 212.0, 14.0);
		vec3 sky = sky_columns(uv.x, TEXTURE_PIXEL_SIZE.x, scenery_phase, scenery_chapter == 1 ? 36.0 : 24.0);
		vec3 a = texture(TEXTURE, vec2(sky.x, uv.y)).rgb;
		vec3 b = texture(TEXTURE, vec2(sky.y, uv.y)).rgb;
		// The moving clouds cannot share static neighbours with the cliffs.
		vec3 clouds = mix(b, a, sky.z);
		source.rgb = mix(source.rgb, clouds, sky_mask);
		paint = mix(paint, expedition_color(clouds), sky_mask);
	}
	// Give ripples and flickering leaves the same continuous light changes as
	// before, while keeping the dry pigment on the new palette.
	vec3 light = scenery(art, source.rgb) - source.rgb;
	source.rgb += light;
	float luma = dot(source.rgb, vec3(0.299, 0.587, 0.114));
	vec3 paper = mix(vec3(luma), source.rgb, saturation);
	paper = mix(paper, paint + light, margin * 0.64);
	vec2 p = floor(SCREEN_UV * view_size / 2.0) * 2.0;
	vec2 world_p = p - graph_origin;
	float grain = sin(world_p.x * 0.075 + sin(world_p.y * 0.047) * 2.0)
		+ sin(world_p.y * 0.115 + world_p.x * 0.024);
	float distance_to_trail = 10000.0;
	for (int i = 0; i < 32; i++) {
		if (i >= node_count) { break; }
		distance_to_trail = min(distance_to_trail, length(p - visited_nodes[i]) - 67.0);
	}
	for (int i = 0; i < 32; i++) {
		if (i >= edge_count) { break; }
		distance_to_trail = min(distance_to_trail, segment_distance(p, visited_edges[i].xy, visited_edges[i].zw) - 35.0);
	}
	// The wash is behind the landmarks and paws, clipped to the original paper.
	float hi = max(source.r, max(source.g, source.b));
	float lo = min(source.r, min(source.g, source.b));
	float paper_mask = smoothstep(0.63, 0.78, luma) * (1.0 - smoothstep(0.22, 0.36, hi - lo));
	float centered_x = p.x - (view_size.x - 1280.0) * 0.5;
	paper_mask *= smoothstep(144.0, 178.0, centered_x) * (1.0 - smoothstep(1090.0, 1140.0, centered_x));
	// End the wash underneath the bottom legend, including taller 16:10 views.
	// A fixed 720px cutoff leaves an unexplored bright band above that legend.
	float footer_top = view_size.y - 96.0;
	paper_mask *= smoothstep(102.0, 120.0, p.y) * (1.0 - smoothstep(footer_top, footer_top + 9.0, p.y));
	float unknown = smoothstep(-3.0, 8.0, distance_to_trail + grain * 3.5);
	// Three quiet ink steps keep the contour pixel-like instead of a blurred halo.
	unknown = floor(unknown * 3.0 + 0.5) / 3.0;
	// A light, low-chroma ink wash keeps unknown branches readable.
	float wash = 0.38 * unknown * paper_mask;
	vec3 result = mix(paper, shade_color.rgb, wash);
	COLOR = vec4(result, source.a);
}
