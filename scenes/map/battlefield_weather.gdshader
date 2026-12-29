shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/map/painted_weather.gdshaderinc"

uniform float scenery_phase = -1.0;
uniform int scenery_chapter = 0;

vec3 woodland(vec3 color, vec2 p, float t) {
	// Direct light on the rear clearing, finer dapples along the nearer verges.
	float distance_scale = mix(1.32, 0.69, smoothstep(50.0, 815.0, p.y));
	float sun = leaf_light(p * distance_scale, 2.0 * t);
	float moving_shadow = mist_bank(p * 0.71, t);
	float grass = smoothstep(0.10, 0.25, color.g - color.b);
	return color + grass * (vec3(0.113, 0.089, 0.031) * sun - vec3(0.087, 0.052, 0.019) * moving_shadow);
}

vec3 dune_pass(vec3 color, vec2 p, float t) {
	if (p.x > 1300.0 && p.y < 188.0) {
		float sea = smoothstep(0.12, 0.24, min(color.g, color.b) - color.r);
		color += sea * vec3(0.27, 0.23, 0.21) * ripples(p, 2.0 * t);
	}
	// A low gust follows the angle of the sand between the darker rock shelves.
	float sand = smoothstep(0.69, 0.81, color.g) * smoothstep(0.16, 0.27, color.r - color.b);
	vec2 slope = vec2(p.x, 2.1 * p.y + 0.56 * p.x);
	float dust = mist_bank(slope * vec2(0.62, 0.89), 3.0 * t);
	float shadow = mist_bank(p * 0.67, t);
	return color + sand * (dust * vec3(0.08, 0.091, 0.09) - shadow * vec3(0.064, 0.068, 0.044));
}

vec3 dusk(vec3 color, vec2 p, float t) {
	// Two banks of ground fog recede behind the stones and the lanterns.
	float turf = smoothstep(0.02, 0.12, color.g - color.r) * smoothstep(0.19, 0.32, color.b);
	float far = mist_bank(p * vec2(0.86, 1.61), t);
	float near = mist_bank(p * vec2(0.63, 1.12), 2.0 * t + 2.4);
	float veil = mix(far, near, smoothstep(172.0, 580.0, p.y));
	return mix(color, vec3(0.75, 0.87, 0.89), 0.26 * turf * veil);
}

void fragment() {
	vec2 center_uv = UV;
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	COLOR.rgb = pigment.rgb;
	vec2 p = center_uv * vec2(1672.0, 941.0);
	if (scenery_phase >= 0.0) {
		float t = TAU * scenery_phase;
		if (scenery_chapter == 0) {
			COLOR.rgb = woodland(COLOR.rgb, p, t);
		} else if (scenery_chapter == 1) {
			COLOR.rgb = dune_pass(COLOR.rgb, p, t);
		} else {
			COLOR.rgb = dusk(COLOR.rgb, p, t);
		}
	}
}
