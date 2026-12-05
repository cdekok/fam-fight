shader_type canvas_item;
// Body-part sprites for the pixel-art fighters.
// The limbs rotate freely and the camera zooms, so plain nearest sampling makes jaggy, shimmering
// edges. This samples the texture (with linear filtering) at the nearest texel centre, except within
// one screen pixel of a texel edge, where it blends: crisp pixels whose edges are anti-aliased.
// Also does the white hit flash and the grey of a knocked-out fighter, like Fighter._c().

uniform float flash = 0.0;
uniform float grey = 0.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;   // the modulate (back limbs are shaded darker)
}

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 uv = UV * size;
	vec2 seam = floor(uv + 0.5);
	uv = seam + clamp((uv - seam) / max(fwidth(uv), vec2(1e-4)), -0.5, 0.5);
	vec4 c = texture(TEXTURE, uv / size);
	c.rgb = mix(c.rgb, mix(c.rgb, vec3(0.55, 0.55, 0.6), 0.45), grey);
	c.rgb = mix(c.rgb, vec3(1.0), flash);
	COLOR = c * tint;
}
