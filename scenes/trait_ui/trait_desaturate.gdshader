shader_type canvas_item;
uniform bool activated = false;
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float gray = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = activated ? tex : vec4(vec3(gray * 0.66 + 0.12), tex.a * 0.85);
}
