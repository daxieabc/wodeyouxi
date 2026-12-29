shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/map/painted_weather.gdshaderinc"

uniform sampler2D paint : source_color, filter_nearest, repeat_disable;
uniform float phase;
uniform bool lake;

float spot(vec2 p, vec2 center, vec2 radius) {
	return 1.0 - smoothstep(0.36, 1.0, length((p - center) / radius));
}

void fragment() {
	vec2 center_uv = UV;
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	vec2 p = center_uv / TEXTURE_PIXEL_SIZE;
	float t = TAU * phase;
	vec3 base = pigment.rgb;
	float sky = 0.0;
	float meadow = 0.0;
	float foliage = 0.0;
	vec2 lantern;
	if (lake) {
		// Opening between the left crown and the tent rope. Preserve the crest.
		sky = span_mask(p.x, 539.0, 1316.0, 90.0) * (1.0 - smoothstep(61.0, 87.0, p.y));
		float water = span_mask(p.x, 493.0, 1510.0, 65.0) * span_mask(p.y, 166.0, 285.0, 7.0);
		if (water > 0.0) {
			float blue = smoothstep(0.094, 0.22, base.b - base.r) * smoothstep(0.61, 0.77, base.b);
			base += vec3(0.21, 0.18, 0.12) * water * blue * ripples(p, t * 3.0);
		}
		meadow = span_mask(p.x, 154.0, 1376.0, 105.0) * span_mask(p.y, 270.0, 641.0, 58.0);
		foliage = spot(p, vec2(280.0, 57.0), vec2(330.0, 145.0));
		lantern = vec2(1543.0, 129.0);
	} else {
		sky = span_mask(p.x, 673.0, 941.0, 36.0) * span_mask(p.y, 164.0, 230.0, 13.0);
		meadow = span_mask(p.x, 287.0, 1306.0, 106.0) * span_mask(p.y, 206.0, 457.0, 75.0);
		foliage = span_mask(p.x, 46.0, 1590.0, 112.0) * (1.0 - smoothstep(130.0, 247.0, p.y));
		lantern = vec2(1266.0, 151.0);
		// Cloth moves below the tied top seam. The bell, beam and visitors stay fixed.
		if (p.x > 1344.0 && p.x < 1436.0 && p.y > 230.0 && p.y < 373.0) {
			float hem = span_mask(p.x, 1344.0, 1436.0, 7.0) * smoothstep(232.0, 348.0, p.y)
				* (1.0 - smoothstep(359.0, 373.0, p.y));
			vec2 breeze = vec2(3.4 * sin(3.0 * t - p.y * 0.025) + 1.15 * cos(5.0 * t), sin(p.x * 0.09 - t * 4.0));
			base = mix(base, expedition_color(texture(paint, center_uv - TEXTURE_PIXEL_SIZE * hem * breeze).rgb), hem);
		}
	}
	if (sky > 0.0) {
		vec3 pass_uv = sky_columns(center_uv.x, TEXTURE_PIXEL_SIZE.x, phase, lake ? 63.0 : 50.0);
		vec3 a = texture(paint, vec2(pass_uv.x, center_uv.y)).rgb;
		vec3 b = texture(paint, vec2(pass_uv.y, center_uv.y)).rgb;
		vec3 drifting = expedition_color(mix(b, a, pass_uv.z));
		float high = smoothstep(0.71, 0.83, min(base.b, drifting.b));
		base = mix(base, drifting, high * sky);
	}
	if (meadow > 0.0) {
		float light = sin(p.x * 0.012 + p.y * 0.015 - t * 2.0 + 0.4 * sin(p.y * 0.085));
		base *= 1.0 + meadow * vec3(0.102, 0.078, 0.033) * light;
	}
	if (foliage > 0.0) {
		float green = smoothstep(0.02, 0.095, base.g - base.b);
		base += vec3(0.12, 0.10, 0.04) * green * foliage * leaf_light(p, t * 2.0);
	}
	float glow = spot(p, lantern, vec2(26.0, 33.0));
	base += glow * vec3(0.14, 0.093, 0.044) * (0.57 * sin(t * 7.0) + 0.34 * cos(t * 11.0));
	COLOR.rgb = base;
}
