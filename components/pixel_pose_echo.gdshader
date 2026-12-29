shader_type canvas_item;
render_mode unshaded;

// Only the current pose's alpha boundary is used. Sampling stays inside its
// atlas region, so neighbouring poses cannot leak into the evasion outline.
uniform vec4 uv_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float edge_width = 1.25;
varying vec4 canvas_tint;

void vertex() { canvas_tint = COLOR; }

float inside_region(vec2 uv) {
	vec2 hi = uv_region.xy + uv_region.zw;
	return step(uv_region.x, uv.x) * step(uv_region.y, uv.y) * step(uv.x, hi.x) * step(uv.y, hi.y);
}

void fragment() {
	float near_alpha = 0.0;
	vec2 lo = uv_region.xy + TEXTURE_PIXEL_SIZE * 0.5;
	vec2 hi = uv_region.xy + uv_region.zw - TEXTURE_PIXEL_SIZE * 0.5;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.785398;
		vec2 sample_uv = UV + vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE * edge_width;
		near_alpha = max(near_alpha, texture(TEXTURE, clamp(sample_uv, lo, hi)).a * inside_region(sample_uv));
	}
	float edge = max(0.0, step(0.1, near_alpha) - step(0.1, texture(TEXTURE, UV).a));
	vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
	float grain = mod(cell.x + cell.y * 3.0, 7.0);
	vec3 ink = grain < 2.0 ? vec3(0.58, 0.63, 0.55) : vec3(0.83, 0.80, 0.66);
	COLOR = vec4(ink, edge * (grain < 1.0 ? 0.5 : 1.0)) * canvas_tint;
}
