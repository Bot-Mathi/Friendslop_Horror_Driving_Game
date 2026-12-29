extends Node3D

# The tazer in the policeman's hand. The sound is 2.6 seconds long: It crackles while he aims, and then it fires

var _victim : CharacterBody3D # The player at the other end of the wire

@onready var SPARK = $Spark
@onready var WIRE = $Wire
@onready var SOUND = $Sound
@onready var HIT_SOUND = $HitSound # The electricity goes through the player or the car

func aim():
	SOUND.play()

func hit(player : CharacterBody3D):
	_victim = player
	HIT_SOUND.global_position = player.global_position + Vector3.UP * 0.7
	HIT_SOUND.play()

func remove_wire():
	_victim = null

func _process(_delta: float) -> void:
	SPARK.visible = SOUND.playing
	SPARK.light_energy = randf_range(0.0, 3.0) # It flickers

	WIRE.visible = visible and is_instance_valid(_victim) and (_victim.is_tazed or _victim.driving)
	if WIRE.visible: # The wire is 1 meter long, so it is stretched to reach the stomach of the player
		var end = _victim.global_position + Vector3.UP * 0.7
		var way = end - SPARK.global_position
		WIRE.global_position = SPARK.global_position + way / 2
		WIRE.global_basis = Basis.looking_at(way).scaled_local(Vector3(1, 1, way.length()))
