shader_type canvas_item;

// Blurs the edge of the screen. The middle stays sharp.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_size = 0.012; // How far the blur reaches. 1 is the whole screen
uniform float sharp_area = 0.25; // How far from the middle the blur starts

void fragment() {
	// The average of 49 points around this pixel
	vec3 color = vec3(0.0);
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 offset = vec2(float(x), float(y)) / 3.0 * blur_size;
			color += textureLod(screen, SCREEN_UV + offset, 2.0).rgb;
		}
	}
	COLOR.rgb = color / 49.0;

	// Invisible in the middle, and fully visible at the edge
	COLOR.a = smoothstep(sharp_area, 0.5, distance(SCREEN_UV, vec2(0.5)));
}
