shader_type canvas_item;
render_mode unshaded;

// The unmodified approved preview is an atlas. Only its high-contrast UI
// regions are sampled; scenery is never drawn by this material.
uniform bool light_glyph = false;
uniform vec4 ink : source_color = vec4(0.1843, 0.2314, 0.2392, 1.0);
varying vec4 item_modulate;

void vertex() {
	item_modulate = COLOR;
}

void fragment() {
	vec3 source = texture(TEXTURE, UV).rgb;
	float value = (source.r + source.g + source.b) / 3.0;
	float coverage = light_glyph ? smoothstep(0.46, 0.79, value) : 1.0 - smoothstep(0.36, 0.60, value);
	COLOR = vec4(ink.rgb, ink.a * coverage) * item_modulate;
}
