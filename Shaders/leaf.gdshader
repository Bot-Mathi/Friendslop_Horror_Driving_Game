shader_type spatial;
render_mode cull_disabled;

uniform sampler2D picture : source_color; // A white leaf. The particles give it a color
uniform float sway = 0.5; // How many meters the leaf moves from side to side
uniform float spin_speed = 2.5;

void vertex() {
	// Every leaf has its own number, so they don't all move the same way
	float time = TIME * spin_speed * (0.6 + 0.8 * fract(float(INSTANCE_ID) * 0.37)) + float(INSTANCE_ID);

	// Turn the leaf around itself while it falls
	mat2 turn = mat2(vec2(cos(time), sin(time)), vec2(-sin(time), cos(time)));
	VERTEX.xy = turn * VERTEX.xy;
	VERTEX.yz = turn * VERTEX.yz;

	VERTEX.x += sin(time * 0.5) * sway;
	VERTEX.z += cos(time * 0.4) * sway;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	ALBEDO = COLOR.rgb * leaf.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	EMISSION = ALBEDO * 0.1; // So you can see them in the dark
	ROUGHNESS = 1.0;
}
