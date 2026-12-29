shader_type canvas_item;

// Makes the screen look like a wildlife camera at night: Black and white, with grain and dark corners.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float brightness = 2.0;
uniform float grain = 0.09; // How strong the noise is
uniform float grain_size = 2.0; // Pixels

float random(vec2 place) {
	return fract(sin(dot(place, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 color = texture(screen, SCREEN_UV).rgb;
	float light = dot(color, vec3(0.3, 0.59, 0.11)) * brightness;

	// New noise 20 times a second
	vec2 pixel = floor(FRAGCOORD.xy / grain_size);
	light += (random(pixel + fract(floor(TIME * 20.0) * 0.137) * 100.0) - 0.5) * grain;

	light = 1.0 - exp(-light); // So the headlights are not too bright
	light *= 1.0 - smoothstep(0.4, 0.8, distance(SCREEN_UV, vec2(0.5))) * 0.7;
	COLOR = vec4(vec3(0.93, 1.0, 0.95) * light, 1.0);
}
