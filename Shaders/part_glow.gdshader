shader_type spatial;
render_mode unshaded, shadows_disabled;

// The glowing outline around the things you can pick up. Part.gd makes a shell around the model that is turned inside out,
// so only the edge of it sticks out. The forest makes everything that is brighter than 1 glow

uniform vec3 color : source_color = vec3(1.0, 0.45, 0.06);
uniform float brightness = 4.8; // Higher makes a bigger glow. Under 3 there is only the outline
uniform float far_size = 0.003; // How much thicker it gets for each meter you are away. Otherwise you can't see it from far away
instance uniform float push_back = 0.0; // Meters. Part.gd sets it. It moves behind the model, so there are no lines in the small cracks

void vertex() {
	vec3 position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; // Seen from the camera
	VERTEX += NORMAL * length(position) * far_size;
	position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(position + normalize(position) * push_back, 1.0);
}

void fragment() {
	ALBEDO = color * brightness;
}
