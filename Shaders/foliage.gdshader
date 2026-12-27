shader_type spatial;
render_mode cull_disabled;

uniform sampler2D palette : source_color, filter_linear_mipmap; // The picture of the plant. Foliage.gd sets this and view_distance
uniform float view_distance = 45.0;
uniform float wind = 0.25;

varying float height;
varying vec3 up;

void vertex() {
	vec3 plant = MODEL_MATRIX[3].xyz;

	// The plants get smaller far away, so they don't pop up out of nowhere
	VERTEX *= 1.0 - smoothstep(view_distance * 0.6, view_distance, distance(plant, CAMERA_POSITION_WORLD));

	// The top of the plant moves the most
	height = max(VERTEX.y, 0.0);
	VERTEX.x += sin(TIME * 1.3 + plant.x * 0.3 + plant.z * 0.2) * wind * height;
	VERTEX.z += sin(TIME * 1.9 + plant.x * 0.5) * wind * 0.5 * height;

	// Give the plant the same light as the ground, so it looks like a part of it
	up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec4 color = texture(palette, UV);
	ALBEDO = color.rgb;
	ALBEDO *= mix(0.55, 1.1, smoothstep(0.0, 0.4, height)); // Darker near the ground
	ALPHA = color.a; // The picture is see-through between the leaves
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	NORMAL = up;
	ROUGHNESS = 1.0;
}
