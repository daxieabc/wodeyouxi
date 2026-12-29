shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

// B: a readable light edge immediately followed by a dark separator. Both
// stay INSIDE the original alpha: no extrusion, painted mask or floor glow.
uniform vec4 edge_color : source_color = vec4(0.91, 0.95, 1.0, 1.0);
uniform vec4 separator_color : source_color = vec4(0.25, 0.17, 0.11, 1.0);
uniform float edge_width = 3.0;
uniform float separator_width = 2.5;
uniform float light_strength = 0.9;
uniform float motion = 1.0;
uniform vec4 uv_region = vec4(0.0, 0.0, 1.0, 1.0);
varying vec4 canvas_tint;

void vertex() {
	canvas_tint = COLOR;
}

float inside_region(vec2 uv) {
	vec2 lo = uv_region.xy;
	vec2 hi = lo + uv_region.zw;
	return step(lo.x, uv.x) * step(lo.y, uv.y) * step(uv.x, hi.x) * step(uv.y, hi.y);
}

vec3 star_ink(vec2 uv, vec3 source, float near_alpha, float far_alpha) {
	near_alpha = smoothstep(0.15, 0.85, near_alpha);
	far_alpha = smoothstep(0.15, 0.85, far_alpha);
	float bright = 1.0 - near_alpha;
	float separator = max(0.0, near_alpha - far_alpha);
	// Only the silhouette edge shimmers; the body uses the same palette at every tier.
	vec2 local_uv = (uv - uv_region.xy) / uv_region.zw;
	float shimmer = 1.0 - motion * 0.07 * (0.5 + 0.5 * sin(TIME * 1.5 + local_uv.y * 8.0));
	vec3 ink = mix(source, separator_color.rgb, separator * 0.60);
	return mix(ink, edge_color.rgb, bright * light_strength * shimmer);
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec3 ink = expedition_color(source.rgb);
	if (source.a > 0.0) {
		float near_alpha = 1.0;
		float far_alpha = 1.0;
		vec2 lo = uv_region.xy + TEXTURE_PIXEL_SIZE * 0.5;
		vec2 hi = uv_region.xy + uv_region.zw - TEXTURE_PIXEL_SIZE * 0.5;
		for (int i = 0; i < 8; i++) {
			float angle = float(i) * 0.785398;
			vec2 direction = vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE;
			vec2 near_uv = UV + direction * edge_width;
			vec2 far_uv = UV + direction * (edge_width + separator_width);
			near_alpha = min(near_alpha, texture(TEXTURE, clamp(near_uv, lo, hi)).a * inside_region(near_uv));
			far_alpha = min(far_alpha, texture(TEXTURE, clamp(far_uv, lo, hi)).a * inside_region(far_uv));
		}
		ink = star_ink(UV, ink, near_alpha, far_alpha);
	}
	COLOR = vec4(ink, source.a) * canvas_tint;
}
