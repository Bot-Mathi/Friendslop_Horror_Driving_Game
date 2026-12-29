shader_type spatial;

// Each type of ground has a picture with the colors, and a picture with the bumps
uniform sampler2D grass_picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D mud_picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel_picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D road_picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

// The pictures are multiplied with these, so they can be made darker or get another color
uniform vec3 grass_color = vec3(1.25);
uniform vec3 old_grass_color = vec3(1.6, 1.3, 1.05);
uniform vec3 mud_color = vec3(1.0);
uniform vec3 wet_mud_color = vec3(0.55, 0.52, 0.5);
uniform vec3 trail_color = vec3(1.3, 1.25, 1.15);

uniform sampler2D noise : repeat_enable;
uniform float road_edge_noise = 1.2; // How many meters the edge of the asphalt goes in and out
uniform float gravel_width = 1.2;
uniform float mud_edge = 0.05; // How wide the change from grass to mud is. 0 is a sharp line

varying vec3 ground_position;
varying float flatness; // 1 is flat ground, 0 is a vertical wall
varying float faces_x; // 1 is a wall that points along x, 0 is a wall that points along z

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	flatness = NORMAL.y;
	faces_x = smoothstep(-0.2, 0.2, abs(NORMAL.x) - abs(NORMAL.z));
	TANGENT = normalize(cross(NORMAL, vec3(0.0, 0.0, -1.0))); // The bumps need to know which way the pictures point
	BINORMAL = cross(TANGENT, NORMAL);
}

// UV.x is the distance to the edge of the road, and UV.y is how muddy it is
// UV2.x is the distance to the edge of the trail, and UV2.y is the distance to the edge of the dirt around the buildings
void fragment() {
	vec2 pos = ground_position.xz;

	// These go from -0.5 to 0.5
	float huge_noise = texture(noise, pos / 70.0).r - 0.5;
	float big_noise = texture(noise, pos / 20.0).r - 0.5;
	float small_noise = texture(noise, pos / 3.0).r - 0.5;
	float tiny_noise = texture(noise, pos / 0.7).r - 0.5;

	// The noise moves the edges, so they are not perfectly smooth
	float road = UV.x + (big_noise + small_noise) * road_edge_noise;
	float mud = UV.y + small_noise * 0.12 + tiny_noise * 0.08;
	float trail = UV2.x + (big_noise + small_noise) * 1.5 + tiny_noise;
	// Only the minimap's camera has no perspective. The dirt around the buildings is not on the map, so you have to find them yourself
	if (PROJECTION_MATRIX[3][3] == 1.0 && UV2.y < 3.0) {
		trail = 10.0;
	}

	// How much there is of each type of ground. 0 is nothing, 1 is only that type
	float mud_amount = smoothstep(-mud_edge, mud_edge, mud);
	float trail_amount = 1.0 - smoothstep(-0.8, 0.5, trail);
	float cliff_amount = 1.0 - smoothstep(0.65, 0.75, flatness + small_noise * 0.1);
	// The gravel gets more and more holes in it further away from the road
	float gravel_amount = smoothstep(-0.2, 0.2, gravel_width * (0.5 + small_noise * 2.0) - road + tiny_noise * 0.6);
	float road_amount = 1.0 - smoothstep(-0.05, 0.05, road);
	float wetness = smoothstep(0.0, 0.25, UV.y + big_noise * 0.3) * mud_amount * (1.0 - trail_amount);

	// Grass and mud both have two colors that slowly change into each other
	vec3 grass = texture(grass_picture, pos / 2.2).rgb;
	grass *= mix(grass_color, old_grass_color, smoothstep(-0.2, 0.25, huge_noise + small_noise * 0.4));
	vec3 dirt = texture(mud_picture, pos / 2.5).rgb;
	vec3 dirt_color = mix(mix(mud_color, wet_mud_color, wetness), trail_color, trail_amount);
	// The cliff is so steep that the picture has to be put on from the side
	vec3 cliff = mix(texture(cliff_picture, ground_position.xy / 7.0).rgb, texture(cliff_picture, ground_position.zy / 7.0).rgb, faces_x);
	cliff *= 0.7;

	float dirt_amount = max(mud_amount, trail_amount);
	ALBEDO = mix(grass, dirt * dirt_color, dirt_amount);
	ALBEDO = mix(ALBEDO, cliff, cliff_amount);
	ALBEDO = mix(ALBEDO, texture(gravel_picture, pos / 1.6).rgb, gravel_amount);
	ALBEDO = mix(ALBEDO, texture(road_picture, pos / 3.0).rgb, road_amount);
	ALBEDO *= 1.0 + small_noise * 0.3 + big_noise * 0.4; // Light and dark spots, so you can't see that the pictures repeat

	NORMAL_MAP = mix(texture(grass_bumps, pos / 2.2).rgb, texture(mud_bumps, pos / 2.5).rgb, dirt_amount);
	NORMAL_MAP = mix(NORMAL_MAP, texture(gravel_bumps, pos / 1.6).rgb, gravel_amount);
	NORMAL_MAP = mix(NORMAL_MAP, texture(road_bumps, pos / 3.0).rgb, road_amount);

	// The wet mud and the asphalt shine a little
	ROUGHNESS = mix(1.0, 0.45, wetness * (1.0 - gravel_amount));
	ROUGHNESS = mix(ROUGHNESS, 0.75 + small_noise * 0.3, road_amount);
	SPECULAR = 0.3;
}
