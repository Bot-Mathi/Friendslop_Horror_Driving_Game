shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// The ring of blue light from the EMP. It is painted on everything the ring reaches: The ground, the trees and the cars.
// It sits on a big ball around the police car, and finds out how far away everything behind each pixel is.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 color : source_color = vec3(0.15, 0.45, 1.0);
uniform float strength = 4.0;
uniform float width = 0.5; // The bright line in front, in meters
uniform float tail = 5.0; // The weak light behind it
uniform float height = 7.0; // How far up the trees it reaches
instance uniform float radius = 10.0; // EMP.gd makes it grow

void fragment() {
	// Where in the forest this pixel is
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view_position = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 position = (INV_VIEW_MATRIX * vec4(view_position.xyz / view_position.w, 1.0)).xyz;
	vec3 way = position - NODE_POSITION_WORLD;

	// How far it is behind the front of the ring. Less than 0 is outside, where the ring hasn't been yet
	float behind = radius - length(way.xz);
	float light = smoothstep(-width, 0.0, behind) * (1.0 - smoothstep(0.0, width, behind));
	light += step(0.0, behind) * 0.12 * pow(max(1.0 - behind / tail, 0.0), 2.0);
	light *= 1.0 - smoothstep(0.0, height, abs(way.y));

	ALBEDO = color * light * strength;
}
