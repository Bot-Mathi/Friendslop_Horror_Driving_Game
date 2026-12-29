shader_type spatial;

uniform vec3 road_color : source_color = vec3(0.13, 0.13, 0.14);
uniform vec3 gravel_color : source_color = vec3(0.27, 0.25, 0.23);
uniform vec3 grass_color : source_color = vec3(0.16, 0.27, 0.11);
uniform vec3 old_grass_color : source_color = vec3(0.24, 0.25, 0.12);
uniform vec3 mud_color : source_color = vec3(0.25, 0.17, 0.1);
uniform vec3 wet_mud_color : source_color = vec3(0.15, 0.1, 0.07);
uniform vec3 trail_color : source_color = vec3(0.32, 0.23, 0.14);
uniform vec3 cliff_color : source_color = vec3(0.36, 0.36, 0.37);

uniform sampler2D noise : repeat_enable;
uniform float road_edge_noise = 1.2; // How many meters the edge of the asphalt goes in and out
uniform float gravel_width = 1.2;
uniform float mud_edge = 0.05; // How wide the change from grass to mud is. 0 is a sharp line

varying vec2 ground_position;
varying float flatness; // 1 is flat ground, 0 is a vertical wall

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	flatness = NORMAL.y;
}

// UV.x is the distance to the edge of the road, and UV.y is how muddy it is
// UV2.x is the distance to the edge of the trail, and UV2.y is the distance to the edge of the dirt around the buildings
void fragment() {
	// These go from -0.5 to 0.5
	float huge_noise = texture(noise, ground_position / 70.0).r - 0.5;
	float big_noise = texture(noise, ground_position / 20.0).r - 0.5;
	float small_noise = texture(noise, ground_position / 3.0).r - 0.5;
	float tiny_noise = texture(noise, ground_position / 0.7).r - 0.5;

	// The noise moves the edges, so they are not perfectly smooth
	float road = UV.x + (big_noise + small_noise) * road_edge_noise;
	float mud = UV.y + small_noise * 0.12 + tiny_noise * 0.08;
	float trail = UV2.x + (big_noise + small_noise) * 1.5 + tiny_noise;
	// Only the minimap's camera has no perspective. The dirt around the buildings is not on the map, so you have to find them yourself
	if (PROJECTION_MATRIX[3][3] == 1.0 && UV2.y < 3.0) {
		trail = 10.0;
	}

	// Grass and mud both have two colors that slowly change into each other
	vec3 grass = mix(grass_color, old_grass_color, smoothstep(-0.2, 0.25, huge_noise + small_noise * 0.4));
	vec3 dirt = mix(mud_color, wet_mud_color, smoothstep(0.0, 0.25, UV.y + big_noise * 0.3));

	ALBEDO = mix(grass, dirt, smoothstep(-mud_edge, mud_edge, mud));
	ALBEDO = mix(trail_color, ALBEDO, smoothstep(-0.8, 0.5, trail));
	ALBEDO = mix(cliff_color, ALBEDO, smoothstep(0.65, 0.75, flatness + small_noise * 0.1));

	// The gravel gets more and more holes in it further away from the road
	float gravel = gravel_width * (0.5 + small_noise * 2.0) - road + tiny_noise * 0.6;
	ALBEDO = mix(ALBEDO, gravel_color, smoothstep(-0.2, 0.2, gravel));
	ALBEDO = mix(road_color, ALBEDO, smoothstep(-0.05, 0.05, road));
	ALBEDO *= 1.0 + small_noise * 0.3 + tiny_noise * 0.35; // Small light and dark spots
	ROUGHNESS = 1.0;
}
