shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/expedition_room/distant_weather.gdshaderinc"
#include "res://scenes/expedition_room/storybook_ink.gdshaderinc"

uniform float cycle;
uniform int region_id;
uniform vec4 sky;
uniform vec4 upper;
uniform vec4 vista;
uniform vec4 side;
uniform vec4 pool;
uniform vec4 leaves;
uniform vec2 lamp;
uniform vec2 lantern;
uniform vec2 steam;
uniform vec2 motes;
uniform vec2 glint;
uniform vec2 water;

float lamplight(vec2 offset, float phase) {
	vec2 d = offset / vec2(14.0, 18.0);
	float r = dot(d, d);
	if (r >= 1.0) return 0.0;
	float flicker = 0.56 * sin(phase * 7.0) + 0.29 * sin(phase * 11.0) + 0.15 * sin(phase * 19.0);
	float halo = (1.0 - r) * (1.0 - r);
	vec2 flame = (offset - vec2(flicker, 1.3 * sin(phase * 5.0))) / vec2(3.2, 6.0);
	float core = max(0.0, 1.0 - dot(flame, flame));
	return halo * (0.028 + 0.13 * flicker) + core * 0.14;
}

void fragment() {
	vec2 center_uv = UV;
	// Match the still illustration before adding motion to the sky and lamps.
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	COLOR = pigment * ink_tint;
	const vec2 frame = vec2(640.0, 360.0);
	vec2 p = center_uv * frame;
	float t = TAU * cycle;
	if (p.y < 184.0) {
		COLOR.rgb = drifting_clouds(COLOR.rgb, p, frame, sky, cycle, region_id == 2);
		if (upper.z > 0.0) {
			COLOR.rgb = drifting_clouds(COLOR.rgb, p, frame, upper, cycle, region_id == 2);
		}
		COLOR.rgb = valley_light(COLOR.rgb, p, vista, t, region_id);
		COLOR.rgb = valley_light(COLOR.rgb, p, side, t + 0.85, region_id);
		if (region_id == 0) COLOR.rgb = floating_leaves(COLOR.rgb, p, leaves, cycle, 1.25);
		float wet = opening(p, pool);
		if (wet > 0.0) {
			float wave = sin(1.14 * p.y - 3.0 * t + 0.13 * p.x) + 0.4 * sin(0.32 * p.x - 2.0 * t);
			COLOR.rgb += wet * (wave * 0.054 + smoothstep(1.02, 1.39, wave) * vec3(0.37, 0.32, 0.21));
		}
	}
	float glow = lamplight(p - lamp, t) + lamplight((p - lantern) * 1.22, t + 1.1);
	COLOR.rgb += vec3(1.0, 0.67, 0.30) * glow;

	vec2 v = p - steam;
	if (abs(v.x) < 14.0 && v.y < 0.0 && v.y > -36.0) {
		float h = -v.y;
		for (int i = 0; i < 2; i++) {
			float age = fract(cycle * 3.0 + float(i) * 0.5);
			float drift = sin(h * 0.26 - 2.0 * t + float(i)) * (0.65 + 0.11 * h);
			float x = drift + h * 0.10 + (float(i) - 0.5) * 3.5;
			float thread = 1.0 - smoothstep(0.0, 1.2 + 1.3 * age, abs(v.x - x));
			float puff = 1.0 - smoothstep(0.0, 9.0, abs(h - 31.0 * age));
			float fade = smoothstep(0.0, 3.0, h) * (1.0 - smoothstep(23.0, 35.0, h));
			COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.96, 0.86), 0.39 * thread * puff * fade * sin(PI * age));
		}
	}

	vec2 dust = p - motes;
	if (abs(dust.x) < 14.0 && abs(dust.y) < 19.0) {
		for (int i = 0; i < 4; i++) {
			float n = float(i);
			float age = fract(cycle * (1.0 + mod(n, 2.0)) + n * 0.38);
			vec2 pos = vec2((n - 1.5) * 5.0 + 3.2 * sin(t * 2.0 + n * 4.0), 34.0 * (0.5 - age));
			float mote = 1.0 - smoothstep(0.22, 1.35, length(dust - pos));
			COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.94, 0.65), 0.78 * mote * sin(PI * age));
		}
	}

	vec2 ripple = p - water;
	if (abs(ripple.x) < 12.0 && abs(ripple.y) < 4.0) {
		for (int i = 0; i < 3; i++) {
			float n = float(i);
			float age = fract(cycle * (4.0 + n) + 0.33 * n);
			vec2 wave = ripple - vec2(sin(4.0 * n) * 5.0 + age * 4.0 - 2.0, 2.2 * (n - 1.0));
			float light = 1.0 - smoothstep(0.0, 1.0, length(wave / vec2(4.7, 0.95)));
			COLOR.rgb += vec3(0.62, 0.51, 0.36) * light * sin(PI * age);
		}
	}

	vec2 metal = p - glint;
	if (dot(metal, metal) < 25.0) {
		float strength = pow(max(0.0, sin(2.0 * t + 0.3)), 12.0);
		float shine = 1.0 - smoothstep(0.0, 1.3, abs(metal.x + 0.32 * metal.y - 6.0 * cos(2.0 * t + 0.3)));
		COLOR.rgb += vec3(0.58, 0.49, 0.34) * strength * shine * (1.0 - dot(metal, metal) / 25.0);
	}
}
