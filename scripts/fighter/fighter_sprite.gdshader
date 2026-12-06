shader_type canvas_item;
// Body-part sprites for the pixel-art fighters.
// The limbs rotate freely and the camera zooms, so plain nearest sampling makes jaggy, shimmering
// edges. This samples the texture (with linear filtering) at the nearest texel centre, except within
// one screen pixel of a texel edge, where it blends: crisp pixels whose edges are anti-aliased.
// Also does the white hit flash and the grey of a knocked-out fighter, like Fighter._c().

uniform float flash = 0.0;
uniform float grey = 0.0;
uniform float scorch = 0.0;   // singed by the grill
// Rim light: a bright edge on the side of each part that faces the stage's light, so the cut-out limbs
// read as rounded and lit by the level. `light_dir` points from the fighter toward the light, in world space.
uniform vec2 light_dir = vec2(-0.55, -0.85);
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform float rim_strength = 0.35;
uniform vec4 ambient : source_color = vec4(1.0);

varying vec4 tint;
varying vec2 local_light;

void vertex() {
	tint = COLOR;   // the modulate (back limbs are shaded darker)
	// The light direction in the sprite's own texture space (the parts rotate and flip freely).
	mat2 m = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy);
	local_light = normalize(inverse(m) * light_dir);
}

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 uv = UV * size;
	vec2 seam = floor(uv + 0.5);
	uv = seam + clamp((uv - seam) / max(fwidth(uv), vec2(1e-4)), -0.5, 0.5);
	vec4 c = texture(TEXTURE, uv / size);
	// Rim: lit texels whose neighbour 2-3 texels toward the light is the outline or empty space.
	vec3 outline = vec3(0.118, 0.094, 0.125);
	bool is_outline = distance(c.rgb, outline) < 0.12;
	if (!is_outline && c.a > 0.5) {
		vec2 base_uv = (floor(UV * size) + 0.5) / size;
		vec2 step_uv = local_light / size;
		vec4 n2 = texture(TEXTURE, base_uv + step_uv * 2.5);
		vec4 n1 = texture(TEXTURE, base_uv + step_uv * 1.2);
		float edge = (n2.a < 0.5 || distance(n2.rgb, outline) < 0.12) ? 1.0 : 0.0;
		edge = max(edge, (n1.a < 0.5 || distance(n1.rgb, outline) < 0.12) ? 1.0 : 0.0);
		c.rgb = mix(c.rgb, c.rgb * 0.5 + rim_color.rgb * 0.75, edge * rim_strength);
	}
	c.rgb *= ambient.rgb;
	c.rgb = mix(c.rgb, mix(c.rgb, vec3(0.55, 0.55, 0.6), 0.45), grey);
	c.rgb = mix(c.rgb, c.rgb * vec3(0.45, 0.38, 0.36), scorch);
	c.rgb = mix(c.rgb, vec3(1.0), flash);
	COLOR = c * tint;
}
