extends SubViewport

# Takes the picture of the vehicle on the left page, where it is pulled apart.
# It is a copy of the real vehicle, so it has the right color. It is in its own small world, so nobody sees it.
# It only takes a new picture when a part is lost or put back on

const MISSING = preload("res://Scenes/Player/Book_Missing.tres") # The gray color for missing parts

# How far each part is moved, in meters on a normal car. x is out to the side,
# y is up, and z is away from the middle, so parts in the front move forward and parts in the back move backwards
const APART = {
	"Engine": Vector3(0, 0.5, 1.1),
	"Battery": Vector3(0.9, 0.5, 0.6),
	"Wheel": Vector3(0.7, -0.1, 0.3),
	"Door_L": Vector3(0.9, 0, 0),
	"Door_R": Vector3(0.9, 0, 0),
	"Back_Door_L": Vector3(0.9, 0, 0.3),
	"Back_Door_R": Vector3(0.9, 0, 0.3),
	"SteeringWheel": Vector3(0, 1.0, 0),
	"Radiator": Vector3(0, 0, 1.0),
	"Hood": Vector3(0, 0.8, 0.2),
	"Headlight": Vector3(0.3, 0, 0.6),
	"Side_Mirror": Vector3(0.4, 0.5, 0),
	"Horn": Vector3(0.4, -0.2, 0.8),
	"Lightbar": Vector3(0, 0.45, 0),
	"Wiper": Vector3(0, 0.5, 0.3),
	"Number_Plate": Vector3(0, 0, 0.6),
}
const NORMAL_LENGTH = 2.5 # Meters between the front and back wheels on a normal car. The Vespa is smaller

@onready var MODELS = $Models
@onready var CAMERA = $Camera3D

func _ready():
	# The game draws in a low resolution and makes it sharp again (FSR). That gives the picture a black background
	scaling_3d_mode = SCALING_3D_MODE_BILINEAR
	scaling_3d_scale = 1.0

func take_picture(car : RigidBody3D):
	for old_model in MODELS.get_children():
		old_model.free()

	var length = car.FRONT_WHEELS[0].position.distance_to(car.BACK_WHEELS[0].position) / NORMAL_LENGTH
	CAMERA.size = 4.0 * length

	var car_model = car.find_child("*_Model")
	var model = car_model.duplicate(0) # 0 means without the scripts
	MODELS.add_child(model)
	model.transform = car_model.transform
	for light in model.find_children("*", "Light3D", true, false): # The siren would make the whole picture red
		light.free()

	for part in car.PARTS.parts:
		var copy
		if car_model.is_ancestor_of(part):
			copy = model.get_node(car_model.get_path_to(part))
		else: # The wheels on the car are not inside the model
			copy = part.duplicate(0)
			MODELS.add_child(copy)

		var place = car.global_transform.affine_inverse() * part.global_transform
		var side = snapped(place.origin, Vector3.ONE * 0.1).sign() # 0 when the part is in the middle
		place.origin += APART[part.name] * Vector3(side.x, 1, side.z) * length
		copy.global_transform = place
		copy.show()
		if part in car.PARTS.missing:
			for mesh in copy.find_children("*", "MeshInstance3D", true, false):
				mesh.material_override = MISSING

	render_target_update_mode = UPDATE_ONCE
