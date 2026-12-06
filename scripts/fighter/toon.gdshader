shader_type spatial;
// The 3D fighters (Puppet3D): pixel-art cel shading with three hard tones, a rim light on the edge that faces the stage's
// light (like fighter_sprite.gdshader does for the 2D sprites) and a little toon highlight on shiny bits.
// Unshaded: the light is worked out here from the stage's light direction, so a fighter needs no lights or
// environment in its little 3D world. Also does the hit flash, the KO grey, the grill scorch and tiger stripes.
render_mode unshaded, cull_back, depth_draw_opaque;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 light_world = vec3(-0.5, 0.8, 0.6);   // toward the light, in the puppet's world
uniform vec4 ambient : source_color = vec4(1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform float rim_strength = 0.35;
uniform vec4 shadow_tint : source_color = vec4(0.6, 0.55, 0.76, 1.0);
uniform float gloss = 0.0;      // > 0: a toon highlight (a bald head, sneakers)
uniform float ink_edge = 0.0;   // > 0: an ink line along this part's own silhouette, about this many texels wide
uniform vec4 ink : source_color = vec4(0.094, 0.078, 0.11, 1.0);
uniform float emit = 0.0;       // 1: glows, ignores the light (light-up shoes, the hoodie logo)
uniform float stripes = 0.0;    // > 0: tiger stripes across `stripe_axis` (in the mesh's own space), this dense
uniform vec3 stripe_axis = vec3(1.0, 0.0, 0.0);
uniform vec4 stripe_color : source_color = vec4(0.3, 0.3, 0.35, 1.0);
uniform float flash = 0.0;
uniform float grey = 0.0;
uniform float scorch = 0.0;

varying vec3 obj;

void vertex() {
	obj = VERTEX;
}

void fragment() {
	vec3 base = albedo.rgb;
	if (stripes > 0.0) {
		float s = dot(obj, stripe_axis) * stripes + sin(dot(obj, vec3(0.9, 1.7, 1.3)) * 1.3) * 0.9;
		base = mix(base, stripe_color.rgb, step(0.5, sin(s)));
	}
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(light_world, 0.0)).xyz);
	float ndl = dot(n, l);
	// Pixel-art shading: flat tones with hard steps (shadow, mid, lit), no gradients.
	float tone = step(-0.2, ndl) * 0.8 + step(0.45, ndl) * 0.2;
	vec3 col = base * mix(shadow_tint.rgb, vec3(1.0), 0.2 + tone * 0.8);
	float fres = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float rim = step(0.62, fres) * step(0.2, ndl);
	col = mix(col, col * 0.5 + rim_color.rgb * 0.8, rim * rim_strength * 1.5);
	if (gloss > 0.0) {
		float spec = dot(reflect(-l, n), VIEW);
		col += rim_color.rgb * step(0.92, spec) * gloss;
	}
	col *= ambient.rgb;
	col = mix(col, base, emit);
	col = mix(col, mix(col, vec3(0.55, 0.55, 0.6), 0.45), grey);
	col = mix(col, col * vec3(0.45, 0.38, 0.36), scorch);
	col = mix(col, vec3(1.0), flash);
	// The part's edge in ink: where the surface turns away within about a texel (fwidth keeps the line one
	// texel wide however big or squashed the part is), so overlapping parts stay readable like the 2D art.
	float nv = dot(n, VIEW);
	col = mix(col, ink.rgb, step(nv, fwidth(nv) * ink_edge));
	ALBEDO = col;
}
