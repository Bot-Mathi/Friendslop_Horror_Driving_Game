extends Node3D

# The policeman when his ribcage opens, and spider legs come out of it. Call kill() on everyone's computer.
# The first time, his hat falls off and becomes its own object in the world

const LOOSE_HAT = preload("res://Scenes/Monsters/Police_Hat.tscn")
const CRACK_TIME = 2.25 # Seconds into the "Kill" animation, when the ribs crack and his head is thrown back

@export var hat_velocity : Vector3 = Vector3(0.7, 2.5, 1.0) # Up, a bit to the side, and behind him
@export var hat_spin : Vector3 = Vector3(5.0, 1.0, -3.0)

var has_hat : bool = true

@onready var ANIMATION = $AnimationPlayer
@onready var HAT = $Armature/Skeleton3D/Head/Hat # Only the model. It follows the head
@onready var LIGHT = $Armature/Skeleton3D/Chest/Light # Without it, you can't see the inside of him at night

func kill():
	ANIMATION.play("Kill")
	LIGHT.hide()
	await get_tree().create_timer(CRACK_TIME).timeout
	LIGHT.show()
	if has_hat:
		drop_hat()

func drop_hat():
	has_hat = false
	HAT.hide()
	var hat = LOOSE_HAT.instantiate()
	hat.name = get_parent().name + "_Hat" # The same name on every computer
	get_tree().current_scene.add_child(hat, true) # Not on the policeman, because he walks away from it
	hat.global_transform = HAT.global_transform.orthonormalized()
	hat.linear_velocity = global_basis * hat_velocity
	hat.angular_velocity = global_basis * hat_spin
