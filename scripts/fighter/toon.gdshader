shader_type spatial;
// The 3D fighters (Puppet3D): cel shading with three crisp (anti-aliased) tones, a rim light on the edge that faces the stage's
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
uniform float ink_scale = 1.0;  // texels of the render per texel of ink_edge (the render's resolution changes)
uniform vec4 ink : source_color = vec4(0.094, 0.078, 0.11, 1.0);
uniform float emit = 0.0;       // 1: glows, ignores the light (light-up shoes, the hoodie logo)
uniform float stripes = 0.0;    // > 0: tiger stripes across `stripe_axis` (in the mesh's own space), this dense
uniform vec3 stripe_axis = vec3(1.0, 0.0, 0.0);
uniform vec4 stripe_color : source_color = vec4(0.3, 0.3, 0.35, 1.0);
// 0: bands across stripe_axis (legs, tail), in the mesh's own space unless part_basis is set. 1: the body, tapering stripes down from the spine. 2: the head,
// bars down the forehead and stripes back across the cheeks. 1 and 2 work in the part's own space (part_basis
// and part_offset place the mesh in it: x forward, y up, z toward the camera), so they run on across meshes.
uniform int stripe_mode = 0;
uniform float stripe_cut = 0.5;   // mode 0: higher is thinner bands
uniform mat3 part_basis = mat3(1.0);
uniform vec3 part_offset = vec3(0.0);
uniform float flash = 0.0;
uniform float grey = 0.0;
uniform float scorch = 0.0;
uniform float wet = 0.0;         // soaked by a water gun: darker, cooler and shiny
instance uniform float sick = 0.0;   // per mesh: the face turning green after a hit in the groin

varying vec3 obj;
varying vec3 part;

// A hard step with its edge smoothed over one screen pixel, so the cel bands don't stair-step.
float aastep(float edge, float x) {
	float w = max(fwidth(x), 1e-4);
	return clamp((x - edge) / w + 0.5, 0.0, 1.0);
}

void vertex() {
	obj = VERTEX;
	part = part_basis * VERTEX + part_offset;
}

void fragment() {
	vec3 base = albedo.rgb;
	if (stripes > 0.0 && stripe_mode == 0) {
		float s = dot(part, stripe_axis) * stripes + sin(dot(part, vec3(0.9, 1.7, 1.3)) * 1.3) * 0.9;
		base = mix(base, stripe_color.rgb, aastep(stripe_cut, sin(s)));
	} else if (stripes > 0.0 && stripe_mode == 1) {
		// Thick at the spine, thinning to a point down the flank; uneven spacing and lengths, a slight sweep back.
		vec3 p = part;
		float s = p.x * stripes + sin(p.y * 0.7 + p.x * 0.3) * 0.8 + sin(p.x * 0.41) * 0.7;
		float t = mix(1.02, 0.05, smoothstep(-3.0, 5.2, p.y)) + 0.2 * sin(p.x * 1.7 + 1.0);
		base = mix(base, stripe_color.rgb, aastep(t, sin(s)));
	} else if (stripes > 0.0 && stripe_mode == 2) {
		vec3 p = part;
		// Bars hanging down the forehead, tapering toward the brow.
		float fs = p.z * stripes * 1.5 + 1.57;
		float ft = mix(1.05, -0.3, smoothstep(1.5, 5.0, p.y));
		float fore = aastep(ft, sin(fs)) * step(1.6, p.y);
		// Stripes sweeping back across the cheeks and the ruff, thick at the back, pointed toward the eyes.
		float cs = p.y * stripes * 1.6 - p.x * 0.45;
		float ct = mix(-0.4, 1.05, smoothstep(-5.0, 2.0, p.x));
		float cheek = aastep(ct, sin(cs)) * step(p.y, 1.2) * step(1.2, abs(p.z));
		base = mix(base, stripe_color.rgb, max(fore, cheek));
	}
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(light_world, 0.0)).xyz);
	float ndl = dot(n, l);
	// Cel shading: flat tones with crisp steps (shadow, mid, lit), and a whisper of gradient inside each band.
	float tone = aastep(-0.2, ndl) * 0.8 + aastep(0.45, ndl) * 0.2 + ndl * 0.06;
	vec3 col = base * mix(shadow_tint.rgb, vec3(1.0), 0.2 + tone * 0.8);
	float fres = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float rim = aastep(0.62, fres) * aastep(0.2, ndl);
	col = mix(col, col * 0.5 + rim_color.rgb * 0.8, rim * rim_strength * 1.5);
	if (gloss > 0.0) {
		float spec = dot(reflect(-l, n), VIEW);
		col += rim_color.rgb * aastep(0.92, spec) * gloss;
	}
	if (wet > 0.0) {
		col = mix(col, col * vec3(0.68, 0.78, 0.92), wet * (1.0 - emit));
		col += vec3(0.75, 0.92, 1.0) * aastep(0.88, dot(reflect(-l, n), VIEW)) * 0.45 * wet * (1.0 - emit);
	}
	col *= ambient.rgb;
	col = mix(col, base, emit);
	col = mix(col, mix(col, vec3(0.55, 0.55, 0.6), 0.45), grey);
	col = mix(col, col * vec3(0.45, 0.38, 0.36), scorch);
	col = mix(col, col * vec3(0.62, 1.0, 0.5) + vec3(0.02, 0.07, 0.0), sick);
	col = mix(col, vec3(1.0), flash);
	// The part's edge in ink: where the surface turns away within a few texels (fwidth keeps the line the same
	// width however big or squashed the part is), so overlapping parts stay readable like the 2D art.
	float nv = dot(n, VIEW);
	float inked = clamp(ink_edge * ink_scale - nv / max(fwidth(nv), 1e-4) + 0.5, 0.0, 1.0);
	col = mix(col, ink.rgb, inked * step(0.001, ink_edge));
	ALBEDO = col;
}
