shader_type canvas_item;
render_mode blend_premul_alpha;
// Shows a 3D puppet's render (Puppet3D) in the level. The puppet is rendered at (a bit over) the screen's own
// resolution with MSAA, so this only has to add the outer silhouette: a smooth ink outline `width` texels wide,
// found by sampling the coverage in a ring (and a half ring, so a thick line never shows gaps).
// The render is premultiplied (MSAA resolves the edges against a clear, transparent background).

uniform vec4 ink : source_color = vec4(0.094, 0.078, 0.11, 1.0);
uniform vec4 halo : source_color = vec4(1.0, 1.0, 1.0, 0.0);   // a light sticker edge around the ink
uniform float halo_width = 3.0;
uniform float width = 1.5;   // the outline, in texels of the render

varying vec4 tint;

void vertex() {
	tint = COLOR;   // the modulate
}

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec4 c = texture(TEXTURE, UV);
	float o = 0.0;
	if (c.a < 0.999) {
		for (int i = 0; i < 16; i++) {
			float a = float(i) * 0.3926991;   // TAU / 16
			vec2 d = vec2(cos(a), sin(a)) * px;
			o = max(o, texture(TEXTURE, UV + d * width).a);
			o = max(o, texture(TEXTURE, UV + d * width * 0.5).a);
		}
	}
	// Ink behind the figure, the figure (premultiplied) over it.
	vec3 rgb = c.rgb + ink.rgb * o * (1.0 - c.a);
	float alpha = c.a + o * (1.0 - c.a);
	if (halo.a > 0.0 && alpha < 0.999) {
		// Outside the ink: a thin light edge that lifts the fighter off a busy background.
		float h = 0.0;
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.5235988;
			h = max(h, texture(TEXTURE, UV + vec2(cos(a), sin(a)) * px * halo_width).a);
		}
		h *= halo.a;
		rgb += halo.rgb * h * (1.0 - alpha);
		alpha += h * (1.0 - alpha);
	}
	COLOR = vec4(rgb * tint.rgb * tint.a, alpha * tint.a);
}
