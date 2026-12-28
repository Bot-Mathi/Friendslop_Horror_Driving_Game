shader_type spatial;

// The new car, the Vespa and all their parts use this.
// It puts a color on the paint, but not on the rust, the dirt, the seats and so on.
// Every model can have its own color. PaintColor.gd sets it

instance uniform vec3 paint_color : source_color = vec3(0.28, 0.33, 0.24);

uniform sampler2D color_picture : source_color, filter_linear_mipmap;
uniform sampler2D orm_picture : filter_linear_mipmap; // Red is paint, green is roughness and blue is metal
uniform sampler2D normal_picture : hint_normal, filter_linear_mipmap;

void fragment() {
	vec3 orm = texture(orm_picture, UV).rgb;
	ALBEDO = texture(color_picture, UV).rgb + paint_color * orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_picture, UV).rgb;
}
