shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The film look over the whole fight, in one full-screen pass (see Cinema): impact ripples, colour fringing on big
// hits, a soft bloom, the stage's colour grade, a comic halftone vignette, anime focus lines and the two-tone
// "impact frame" of a finishing blow. The bloom reads the screen texture's own mipmaps, so it needs no extra passes.
// Everything that is off is skipped (the uniforms branch for the whole screen at once).

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec4 ripples[4];          // centre (screen uv), radius (in screen heights), strength
uniform int ripple_count = 0;
uniform float fringe = 0.0;       // colour fringing toward the edges
uniform float bloom = 0.35;
uniform float bloom_threshold = 0.72;
uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 light_tint = vec3(1.0);
uniform float contrast = 1.06;
uniform float saturation = 1.12;
uniform float vignette = 0.3;
uniform vec4 vignette_color : source_color = vec4(0.05, 0.03, 0.14, 1.0);
uniform vec2 focus = vec2(0.5);   // where the focus lines and the impact frame point (screen uv)
uniform float lines = 0.0;        // focus lines, 0..1
uniform vec4 line_color : source_color = vec4(1.0);
uniform float impact = 0.0;       // the two-tone impact frame, 0..1
uniform vec4 impact_color : source_color = vec4(1.0);
uniform float time = 0.0;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.545);
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = size.x / size.y;
	vec2 uv = SCREEN_UV;
	for (int i = 0; i < ripple_count; i++) {
		vec2 d = (uv - ripples[i].xy) * vec2(aspect, 1.0);
		float dist = length(d);
		float band = (dist - ripples[i].z) / 0.07;
		if (abs(band) < 1.0) {
			float push = sin(band * PI) * (1.0 - abs(band)) * ripples[i].w;
			uv -= d / max(dist, 1e-4) * push / vec2(aspect, 1.0);
		}
	}
	vec3 col;
	if (fringe > 0.0005) {
		vec2 off = (uv - 0.5) * fringe;
		col.r = textureLod(screen, uv + off, 0.0).r;
		col.g = textureLod(screen, uv, 0.0).g;
		col.b = textureLod(screen, uv - off, 0.0).b;
	} else {
		col = textureLod(screen, uv, 0.0).rgb;
	}
	if (bloom > 0.0) {
		vec3 glow = textureLod(screen, uv, 3.0).rgb * 0.45 + textureLod(screen, uv, 4.5).rgb * 0.35
				+ textureLod(screen, uv, 6.0).rgb * 0.2;
		float peak = max(glow.r, max(glow.g, glow.b));
		glow *= smoothstep(bloom_threshold, 1.0, peak);
		col += glow * bloom * (1.0 - col);   // a screen blend: never clips to flat white
	}
	// The grade: split toning, contrast around the middle, saturation.
	float luma = dot(col, LUMA);
	col *= mix(shadow_tint, light_tint, smoothstep(0.1, 0.8, luma));
	col = mix(vec3(dot(col, LUMA)), col, saturation);
	col = mix(col, col * col * (3.0 - 2.0 * col), contrast);

	vec2 c = (SCREEN_UV - 0.5) * 2.0;
	float edge = dot(c * vec2(0.86, 0.94), c * vec2(0.86, 0.94));
	if (vignette > 0.0) {
		// Smooth in the middle distance, breaking up into printed dots in the corners.
		float v = smoothstep(0.55, 1.75, edge);
		vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * (SCREEN_UV * vec2(aspect, 1.0)) * 95.0;
		float dots = length(fract(g) - 0.5);
		float ink = smoothstep(0.06, -0.06, dots - v * 0.62);
		col = mix(col, vignette_color.rgb, clamp(v * 0.75 + ink * v * 0.35, 0.0, 1.0) * vignette);
	}
	vec2 f = (SCREEN_UV - focus) * vec2(aspect, 1.0);
	if (lines > 0.0) {
		float a = atan(f.y, f.x) / TAU + 0.5;
		float beat = floor(time * 18.0);
		float cell = a * 90.0;
		float r = hash(floor(cell) + beat * 7.0);
		float start = mix(0.95, 0.42, r) + (1.0 - lines) * 0.6;
		float w = abs(fract(cell) - 0.5) * 2.0;
		float len = length(f);
		float spike = step(0.35, r) * smoothstep(0.0, 0.08, (len - start) * 0.55 - w * 0.28 + 0.02);
		col = mix(col, line_color.rgb, spike * 0.85 * min(lines * 1.5, 1.0));
	}
	if (impact > 0.0) {
		// A single comic frame: everything in ink or in the hitter's colour, with rays from the hit.
		float a = atan(f.y, f.x) / TAU + 0.5;
		float ray = step(0.5, hash(floor(a * 64.0))) * smoothstep(0.12, 0.5, length(f));
		float lit = smoothstep(0.42, 0.46, luma + ray * 0.25);
		vec3 two = mix(vec3(0.06, 0.04, 0.1), mix(impact_color.rgb, vec3(1.0), lit * 0.75), lit);
		col = mix(col, two, impact);
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
