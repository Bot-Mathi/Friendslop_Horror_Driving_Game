extends Node3D

# The moths on a car or a Vespa. They are hidden until it drives past a streetlight with moths (MothSwarm.gd). This is what they do:
# 1: They fly from the streetlight, and sit down on the headlights. Only these are real models. The Cloud around them is particles
# 2: The headlights get weaker and weaker, but they never go completely out
# 3: The only way to get rid of them is to turn off the headlights. After 20 to 30 seconds in the dark, they fly away and vanish.
#    Those are also particles, in the Burst node
# The host decides when they attach and leave, and tells the others. Everything else happens on each computer

const DELAY = 0.08 # Seconds between each moth that takes off
const SEAT_HEIGHT = 0.04 # How far the glass sticks out from the middle of the headlight

@export var moth : PackedScene
@export var moth_count : int = 12 # Only the models. How many particles there are is the Amount on Cloud and Burst
@export var attach_time : float = 1.5 # Seconds it takes to fly from the streetlight to the headlights
@export var cover_time : float = 20.0 # Seconds from they sit down until the headlights are almost gone
@export var weakest_light : float = 0.1 # How much is left of the headlights then. 1 is everything
@export var shortest_dark_time : float = 20.0 # How many seconds the headlights have to be off before they leave
@export var longest_dark_time : float = 30.0

var is_attached : bool = false
var _moths = []
var _start : Vector3 # The streetlight they came from
var _time : float = 0.0 # Seconds since they left it
var _dark_time : float = 0.0 # How long the headlights have been off. Only the host uses these two
var _leave_time : float = 0.0

@onready var CAR = get_parent()
@onready var SWARM = $Swarm
@onready var BURST = $Burst
@onready var MAP_MARKER = $MapMarker
@onready var FLUTTER_SOUND = $Flutter
@onready var ATTACH_SOUND = $Attach # These two pick a random one of two
@onready var LEAVE_SOUND = $Burst/Leave

func _ready():
	for i in moth_count:
		var new_moth = moth.instantiate()
		SWARM.add_child(new_moth)
		_moths.append(new_moth)
	show_moths(false)

# Only runs while they are on the car
func _physics_process(delta: float) -> void:
	_time += delta
	CAR.LIGHTS.dim(lerp(1.0, weakest_light, clamp((_time - attach_time) / cover_time, 0.0, 1.0)))
	for i in moth_count:
		move_moth(i)
	if multiplayer.is_server():
		wait_for_dark(delta)

# It also counts when the battery is dead
func wait_for_dark(delta : float):
	_dark_time += delta
	if CAR.is_on("Lights"):
		_dark_time = 0.0
	if _dark_time > _leave_time:
		leave.rpc()

@rpc("any_peer", "call_local")
func attach(streetlight : Vector3):
	_start = streetlight
	_time = 0.0
	_dark_time = 0.0
	_leave_time = randf_range(shortest_dark_time, longest_dark_time)
	show_moths(true)
	ATTACH_SOUND.play()

@rpc("any_peer", "call_local")
func leave():
	BURST.global_transform = global_transform # It stays here when the car drives on
	BURST.restart()
	LEAVE_SOUND.play()
	CAR.LIGHTS.dim(1.0)
	show_moths(false)

func show_moths(on : bool):
	is_attached = on
	SWARM.visible = on
	FLUTTER_SOUND.playing = on
	MAP_MARKER.visible = on
	set_physics_process(on)
	for new_moth in _moths:
		new_moth.get_node("AnimationPlayer").active = on

# First it flies to the headlight, and then it stays there
func move_moth(i : int):
	var seat = get_seat(i)
	var flight = clamp((_time - i * DELAY) / attach_time, 0.0, 1.0)
	if flight == 1:
		_moths[i].global_transform = seat
		play(_moths[i], "Sit")
		return

	var pos = _start.lerp(seat.origin, smoothstep(0, 1, flight))
	pos += Vector3(sin(_time * 7 + i * 2), sin(_time * 12 + i), cos(_time * 7 + i * 2)) * 0.3 * (1 - flight) # It flutters around on the way
	_moths[i].global_transform = Transform3D(Basis.looking_at(seat.origin - _start), pos)
	play(_moths[i], "Fly")

# Half of them sit on each headlight, with their feet on the glass, and crawl around a bit.
# If one headlight is gone, they all sit on the other
func get_seat(i : int) -> Transform3D:
	var lamps = CAR.LIGHTS.get_lamps()
	var crawl = sin(_time * 0.6 + i) * 0.7
	var place = Vector2.from_angle(i * 2.4 + crawl) * 0.1 * sqrt(float(i) / moth_count) # Spreads them out evenly in a circle
	var turned = Basis(Vector3.BACK, i * 2.0 + crawl * 2) * Basis(Vector3.RIGHT, PI / 2)
	return lamps[i % lamps.size()].global_transform * Transform3D(turned, Vector3(place.x, place.y, SEAT_HEIGHT))

func play(new_moth : Node3D, animation : String):
	var player = new_moth.get_node("AnimationPlayer")
	if player.current_animation != animation:
		player.play(animation, 0.2)
		player.seek(randf() * player.current_animation_length) # So they don't all flap at the same time
