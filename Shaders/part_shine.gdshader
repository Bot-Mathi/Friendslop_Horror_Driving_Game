shader_type spatial;
render_mode blend_add, ambient_light_disabled, shadows_disabled, fog_disabled;

// Lies on top of the parts that fell off a car. It is invisible in the dark,
// but shines back at you when the light comes from where you are, like the reflectors on a bike

uniform float shine = 0.6;
uniform vec3 shine_color : source_color = vec3(1.0, 0.95, 0.8);

void fragment() {
	ALBEDO = shine_color;
	SPECULAR = 0.0;
}

void light() {
	float same_way = max(dot(LIGHT, VIEW), 0.0); // 1 when the light comes from right behind you
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pow(same_way, 8.0) * shine;
}
