shader_type canvas_item;
// Shows a 3D puppet's low-res render (Puppet3D) as pixel art: like fighter_sprite.gdshader, it samples at the
// nearest texel centre, blending only within one screen pixel of a texel edge, so the texels stay crisp squares
// at any zoom without shimmering. Outer silhouette: an empty texel next to the figure becomes the ink outline.

uniform vec4 ink : source_color = vec4(0.094, 0.078, 0.11, 1.0);

varying vec4 tint;

void vertex() {
	tint = COLOR;   // the modulate
}

vec4 texel(sampler2D tex, vec2 uv, vec2 size) {
	vec4 c = texture(tex, uv);
	if (c.a < 0.5) {
		vec2 d = 1.0 / size;
		float near = max(max(texture(tex, uv + vec2(d.x, 0.0)).a, texture(tex, uv - vec2(d.x, 0.0)).a),
				max(texture(tex, uv + vec2(0.0, d.y)).a, texture(tex, uv - vec2(0.0, d.y)).a));
		if (near > 0.5)
			return ink;
	}
	return c;
}

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 uv = UV * size;
	vec2 seam = floor(uv + 0.5);
	vec2 f = clamp((uv - seam) / max(fwidth(uv), vec2(1e-4)), -0.5, 0.5);
	// The four texels around the nearest corner, mixed only across the screen pixel that straddles their edge.
	vec4 a = texel(TEXTURE, (seam + vec2(-0.5, -0.5)) / size, size);
	vec4 b = texel(TEXTURE, (seam + vec2(0.5, -0.5)) / size, size);
	vec4 c = texel(TEXTURE, (seam + vec2(-0.5, 0.5)) / size, size);
	vec4 d = texel(TEXTURE, (seam + vec2(0.5, 0.5)) / size, size);
	vec2 w = f + 0.5;
	COLOR = mix(mix(a, b, w.x), mix(c, d, w.x), w.y) * tint;
}
