shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A cheap way to make light shine through fog. It is just a see-through cone under the lamp
uniform vec3 color : source_color = vec3(1.0, 0.7, 0.4);
uniform float strength = 0.25;
uniform float view_distance = 95.0;

void fragment() {
	// Strongest at the top, and gone at the bottom
	float fade = pow(1.0 - UV.y * 2.0, 2.0);
	// Soft at the sides of the cone
	fade *= pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	// The fog hides it from far away, and it goes away when the camera is inside it
	fade *= 1.0 - smoothstep(0.0, view_distance, length(VERTEX));
	fade *= smoothstep(0.5, 4.0, length(VERTEX));

	ALBEDO = color * strength * fade;
}
