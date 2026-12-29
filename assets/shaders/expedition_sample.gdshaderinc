// Read one source pixel for each fragment, even on linearly filtered canvases.
// The neighbouring values classify outlines and never blur the central pixel.
	ivec2 last_texel = textureSize(TEXTURE, 0) - 1;
	ivec2 here = clamp(ivec2(center_uv / TEXTURE_PIXEL_SIZE), ivec2(0), last_texel);
	vec4 pigment = texelFetch(TEXTURE, here, 0);
	pigment.rgb = expedition_detail(pigment.rgb,
		texelFetch(TEXTURE, max(here - ivec2(1, 0), ivec2(0)), 0).rgb,
		texelFetch(TEXTURE, min(here + ivec2(1, 0), last_texel), 0).rgb,
		texelFetch(TEXTURE, max(here - ivec2(0, 1), ivec2(0)), 0).rgb,
		texelFetch(TEXTURE, min(here + ivec2(0, 1), last_texel), 0).rgb);
