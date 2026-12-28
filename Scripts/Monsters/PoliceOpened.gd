extends Node3D

# The policeman when he splits open. Call open() on everyone's computer.
# The first time, his hat falls off and becomes its own object in the world

const LOOSE_HAT = preload("res://Scenes/Monsters/Police_Hat.tscn")
const SPLIT_TIME = 0.6 # Seconds into the "Open" animation, when his head splits

@export var hat_velocity : Vector3 = Vector3(0.7, 2.5, 1.0) # Up, a bit to the side, and behind him
@export var hat_spin : Vector3 = Vector3(5.0, 1.0, -3.0)

var has_hat : bool = true

@onready var ANIMATION = $AnimationPlayer
@onready var HAT = $Armature/Skeleton3D/Head/Hat # Only the model. It follows the head

func open():
	ANIMATION.play("Open")
	if has_hat:
		has_hat = false
		await get_tree().create_timer(SPLIT_TIME).timeout
		drop_hat()

func drop_hat():
	HAT.hide()
	var hat = LOOSE_HAT.instantiate()
	hat.name = get_parent().name + "_Hat" # The same name on every computer
	get_tree().current_scene.add_child(hat, true) # Not on the policeman, because he walks away from it
	hat.global_transform = HAT.global_transform.orthonormalized()
	hat.linear_velocity = global_basis * hat_velocity
	hat.angular_velocity = global_basis * hat_spin
