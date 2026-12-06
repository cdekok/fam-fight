shader_type canvas_item;
// Aerial perspective for a parallax layer: blends everything drawn on it toward the sky's haze colour,
// so the farther layers sit back. The amount runs from `far_amount` at local y = `y_far` to `near_amount`
// at y = `y_near` (things higher up in a layer are farther back), and the colours lose some saturation
// and contrast on the way. Outlines are hazed too, so distant shapes stop competing with the fight.

uniform vec4 haze_color : source_color = vec4(0.8, 0.93, 0.98, 1.0);
uniform float far_amount = 0.3;
uniform float near_amount = 0.0;
uniform float y_far = 0.0;
uniform float y_near = 100.0;
uniform float desaturate = 0.5;   // how much saturation goes, relative to the haze amount

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	vec4 c = COLOR;
	float amount = mix(far_amount, near_amount, smoothstep(y_far, y_near, local_y));
	float grey = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, vec3(grey), desaturate * amount);
	c.rgb = mix(c.rgb, haze_color.rgb, amount);
	COLOR = c;
}
