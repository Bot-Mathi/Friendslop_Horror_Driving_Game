shader_type spatial;
render_mode cull_disabled;

// The moths in the particles around the headlights and the streetlights. They have no animations, so this flaps their wings

uniform sampler2D picture : source_color, hint_default_white; // MothSwarm.gd takes it from the model. The low poly moth only has colors
uniform float flap_speed = 50.0;
uniform float flap_angle = 1.0;
uniform float glow = 0.03; // So you can see them in the dark
const float WING_ROOT = 0.007; // The wings start this far from the middle

void vertex() {
	float angle = flap_angle * sin(TIME * flap_speed + float(INSTANCE_ID) * 1.7);
	float wing = max(abs(VERTEX.x) - WING_ROOT, 0.0);
	float side = sign(VERTEX.x);
	VERTEX.x -= side * wing * (1.0 - cos(angle));
	VERTEX.y += wing * sin(angle);
	// Particles fly towards their own Y, so turn the head that way
	VERTEX = vec3(VERTEX.x, -VERTEX.z, VERTEX.y);
	NORMAL = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
}

void fragment() {
	ALBEDO = texture(picture, UV).rgb * COLOR.rgb;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.5); // The wings are thin, so light shines through them
	EMISSION = ALBEDO * glow;
}
