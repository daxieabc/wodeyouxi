shader_type canvas_item;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

// In sprite-local pixels, including the authored lift and attack displacement.
uniform vec2 grid_anchor;
uniform vec4 texel_bounds;
uniform vec4 idle_neighbors;
uniform bool guide_detail = false;
uniform vec4 evolution_color : source_color = vec4(0.0);
varying vec4 canvas_tint;

void vertex() {
	canvas_tint = COLOR;
	mat4 view = CANVAS_MATRIX * MODEL_MATRIX;
	vec2 axis = vec2(view[0].x, view[1].y);
	if (abs(view[0].y) + abs(view[1].x) < 0.0001 && min(abs(axis.x), abs(axis.y)) > 0.0001) {
		// Move the whole quad together, never the gameplay node or individual corners.
		vec2 foot = (view * vec4(grid_anchor, 0.0, 1.0)).xy;
		VERTEX += (floor(foot + 0.5) - foot) / axis;
	}
}

bool in_frame(vec2 pixel) {
	return all(greaterThanEqual(pixel, texel_bounds.xy)) && all(lessThan(pixel, texel_bounds.zw));
}

// Portion of one output pixel covered by the three nearest source texels.
vec3 coverage(float phase, float span) {
	float left = clamp(0.5 * span - phase, 0.0, 1.0);
	float right = clamp(0.5 * span + phase - 1.0, 0.0, 1.0);
	float middle = min(phase, span * 0.5) + min(1.0 - phase, span * 0.5);
	return vec3(left, middle, right) / (left + middle + right);
}

void fragment() {
	vec2 source = UV / TEXTURE_PIXEL_SIZE;
	// Stabilize exact texel boundaries against interpolation roundoff between draws.
	vec2 p = floor(source * 64.0 + 0.5) / 64.0;
	vec2 base = floor(p);
	vec2 span = fwidth(source);
	vec4 core = in_frame(base) ? texelFetch(TEXTURE, ivec2(base), 0) : vec4(0.0);

	// During breathing only, reject a one-frame pinhole or fleck on a stationary
	// rim. A moving neighbour or a thin feature such as a toe vetoes the repair.
	if (idle_neighbors != vec4(0.0) && in_frame(base - 1.0) && in_frame(base + 1.0)) {
		ivec2 prev = ivec2(base + idle_neighbors.xy);
		ivec2 next = ivec2(base + idle_neighbors.zw);
		vec4 a = texelFetch(TEXTURE, prev, 0);
		vec4 b = texelFetch(TEXTURE, next, 0);
		if (abs(a.a - core.a) > 0.99 && a.a == b.a && length((a.rgb - b.rgb) * a.a) < 0.16) {
			float solid = 0.0;
			bool still = true;
			for (int i = 0; i < 9; i++) {
				if (i != 4) {
					ivec2 d = ivec2(i % 3 - 1, i / 3 - 1);
					float alpha = texelFetch(TEXTURE, ivec2(base) + d, 0).a;
					solid += alpha;
					if (alpha != texelFetch(TEXTURE, prev + d, 0).a || alpha != texelFetch(TEXTURE, next + d, 0).a) {
						still = false;
						break;
					}
				}
			}
			if (still && solid >= 3.0 && solid <= 6.0) {
				core = a;
			}
		}
	}
	vec4 color = core;
	// Enlarged guide art only. Sharpen the painted side of a line while
	// respecting the authored alpha mask and the bounds of this atlas frame.
	if (guide_detail && core.a > 0.0 && max(span.x, span.y) < 1.0 && in_frame(base - 1.0) && in_frame(base + 1.0)) {
		vec3 neighbors = vec3(0.0);
		float rim = 0.0;
		for (int i = 0; i < 4; i++) {
			ivec2 d = (i < 2) ? ivec2(2 * i - 1, 0) : ivec2(0, 2 * i - 5);
			vec4 sample_color = texelFetch(TEXTURE, ivec2(base) + d, 0);
			neighbors += mix(core.rgb, sample_color.rgb, sample_color.a);
			rim = max(rim, 1.0 - sample_color.a);
		}
		vec3 detail = core.rgb - neighbors * 0.25;
		vec3 ink = core.rgb + clamp(detail * 1.25, vec3(-0.14), vec3(0.10));
		color.rgb = clamp(ink * (1.0 - rim * 0.16), vec3(0.0), vec3(1.0));
	}
	if (max(span.x, span.y) > 1.001) {
		vec3 wx = coverage(fract(p.x), span.x);
		vec3 wy = coverage(fract(p.y), span.y);
		vec4 total = vec4(0.0);
		vec4 center = vec4(0.0);
		vec3 ink = vec3(1.0);
		for (int y = 0; y < 3; y++) {
			for (int x = 0; x < 3; x++) {
				vec2 pixel = base + vec2(float(x - 1), float(y - 1));
				if (in_frame(pixel)) {
					vec4 c = (x == 1 && y == 1) ? core : texelFetch(TEXTURE, ivec2(pixel), 0);
					float weight = wx[x] * wy[y];
					// A narrow painted line should not disappear under a light cheek.
					ink = min(ink, mix(vec3(1.0), c.rgb, smoothstep(0.015, 0.13, c.a * weight)));
					c.rgb *= c.a;
					if (x == 1 && y == 1) {
						center = c;
					}
					total += c * weight;
				}
			}
		}
		// Keep the ink and eye highlights crisp. Never mix adjacent animation frames.
		vec4 resolved = mix(total, center, 0.43 * smoothstep(0.5, 1.0, total.a) * center.a);
		vec3 paint = resolved.rgb / max(resolved.a, 0.0001);
		paint = mix(paint, min(paint, ink), 0.46 * (1.0 - smoothstep(0.72, 1.0, total.a)));
		float alpha = mix(resolved.a, smoothstep(0.10, 0.78, resolved.a), 0.68);
		color = vec4(paint, alpha);
	}
	color.rgb = expedition_color(color.rgb);
	if (evolution_color.a > 0.0 && color.a > 0.0) {
		// Color the midtone fur and reflected light down near the feet.
		// Preserve the painted ink, whites and alpha of each original pose.
		float value = dot(color.rgb, vec3(0.30, 0.58, 0.12));
		float weight = smoothstep(0.10, 0.36, value) * (1.0 - smoothstep(0.75, 1.0, value));
		float height = (p.y - texel_bounds.y) / max(1.0, texel_bounds.w - texel_bounds.y);
		vec3 shine = evolution_color.rgb * (0.45 + value) + vec3(0.14 * value);
		color.rgb = mix(color.rgb, min(shine, vec3(1.0)), weight * (0.20 + smoothstep(0.57, 0.88, height) * 0.44));
	}
	COLOR = color * canvas_tint;
}
