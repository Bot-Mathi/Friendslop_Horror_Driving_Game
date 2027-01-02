extends RigidBody3D

# Everything the car and the Vespa have in common: The engine, the gears, the brakes, the steering and multiplayer.
# car.gd and Vespa.gd extend this script, and add what is special for each of them.
# The numbers here are the ones the car uses. The Vespa has its own numbers in Vespa.tscn

const RADIANS_TO_RPM = 60.0 / TAU
const WIPER_ANGLE = 150.0 # How many degrees the wiper turns
const WIPER_TIME = 1.2 # Seconds it takes to go up and down again
const HOOD_ANGLE = 60.0 # How many degrees the hood opens
const HOOD_SPEED = 120.0 # Degrees per second

# The switches in the book (Book.gd), and the parts they need. A switch is dead when one of its parts is gone.
# They are in the same order in the book, with 4 in each row. The book skips the ones a vehicle doesn't have
const SWITCH_PARTS = {
	"Engine": ["Engine", "Battery"],
	"Handbrake": [],
	"Lights": ["Headlight", "Battery"], # One headlight is enough
	"Cabin light": ["Battery"],
	"Open hood": ["Hood"], # It also opens without a battery
	"Open trunk": [],
	"Wiper": ["Wiper", "Battery"],
	"Horn": ["Horn", "Battery"],
	"Siren light": ["Lightbar", "Battery"],
	"Siren sound": ["Lightbar", "Battery"],
}

@export_group("Engine")
@export var max_torque : float = 700.0
@export var max_rpm : float = 7000.0
@export var idle_rpm : float = 700.0
@export var engine_drag : float = 0.009 # Slows the car down when you let go of the throttle
@export var torque_curve : Curve # How much of max_torque we get, from 0 rpm to max_rpm

@export_group("Gears")
@export var gear_ratios : Array[float] = [3.01, 2.07, 1.43, 1.0, 0.84, 0.5]
@export var reverse_ratio : float = 3.28
@export var final_drive : float = 3.45 # Every gear is multiplied by this
@export var shift_time : float = 0.15
@export var shift_up_rpm : float = 6300.0
@export var shift_down_rpm : float = 4900.0

@export_group("Grip")
@export var back_grip : float = 1.35 # More than 1 climbs hills better, and slides less in turns
@export var wheelspin_grip : float = 0.3 # Grip left in the back wheels with throttle and handbrake together

@export_group("Brakes")
@export var front_brake_torque : float = 1750.0
@export var rear_brake_torque : float = 500.0 # Lower than the front, so the back does not slide out when braking
@export var handbrake_torque : float = 2000.0 # Enough to lock the back wheels
@export var handbrake_front_torque : float = 1200.0 # Makes the handbrake stop quicker. Higher drifts less

@export_group("Steering")
@export var max_steering_angle : float = 40.0
@export var steering_speed : float = 90.0 # The faster the car drives, the slower it steers
@export var high_speed_steering : float = 0.08 # Higher turns the wheels less when it drives fast
@export var countersteer_assist : float = 1.0 # Turns the wheels towards where the car is sliding

@export_group("Missing Parts")
@export var overheat_speed : float = 14.0 # Without a radiator, the engine has no power above this speed. 14 is 50 km/h

@export_group("Sound")
@export var volume : float = 0.7 # Twice as loud with full throttle
@export var lowest_pitch : float = 0.52 # How deep the engine sounds at 0 rpm. Only the Vespa uses these two. The cars have EngineLoops.gd
@export var highest_pitch : float = 1.61 # At max_rpm
@export var starter_time : float = 0.8 # Seconds you only hear the starter, before the engine runs

@export_group("Stability")
@export var air_drag : float = 0.55
@export var anti_spin : float = 60000.0

@export_group("Multiplayer")
@export var network_smoothing : float = 10.0 # How fast the car glides to its real position when someone else drives

# The ids of the people in the vehicle. 0 is nobody
var driver : int = 0
var passenger : int = 0

# True is on. The trunk (Storage.gd), the car and the police car add more
var switches = {"Engine": false, "Lights": false, "Wiper": false, "Horn": false, "Handbrake": true, "Open hood": false}

var handbrake_locked : bool: # E on the lever, or the switch in the book. It stays on or off when you leave the car
	get: return switches["Handbrake"]
	set(on): switches["Handbrake"] = on
var handbrake_held : bool = false # Space while driving. It lets go when you do
var handbrake_on : bool = true # True when the handbrake is locked or held

var open_doors = [] # The doors someone is climbing through. The players set this
var cables : Node3D # The cables on the battery (Cables.gd). It is null if there are none

var carried_by : CharacterBody3D # The bat that flies away with it (Bat.gd)

var stun_time : float = 0.0 # Seconds left before it works again after a tazer hit it. The battery is fine

var is_unbreakable : bool = false # No parts fall off in a crash. The police use it while they chase someone

var throttle : float = 0.0
var brake : float = 0.0
var steering_input : float = 0.0

var speed : float = 0.0 # Meters per second. Negative when driving backwards
var steering : float = 0.0
var wheel_turn : float = 0.0 # How far the steering wheel is turned. 1 is all the way to the left, and -1 is to the right
var rpm : float = 0.0
var gear : int = 1 # -1 is reverse
var _shift_timer : float = 0.0
var _wiper_timer : float = 0.0 # Above 0 while the wiper moves
var _engine_time : float = 0.0 # Seconds since the engine started. 0 is off
var _still_time : float = 0.0 # Seconds the car has been standing still with the handbrake on

# How the car moves on the computer that controls it. The Synchronizer node sends these to everyone,
# together with the steering, the engine and the wheels
var network_position : Vector3
var network_rotation : Quaternion
var network_velocity : Vector3
var network_spin : Vector3

@onready var FRONT_WHEELS = find_children("Front*", "RayCast3D")
@onready var BACK_WHEELS = find_children("Back*", "RayCast3D")
@onready var WHEELS = FRONT_WHEELS + BACK_WHEELS
@onready var ENGINE_SOUND = $EngineSound
@onready var ENGINE_STARTS = $EngineStarts
@onready var ENGINE_STOPS = $EngineStops
@onready var HORN_SOUND = $HornSound
@onready var WIPER = find_child("Wiper")
@onready var HOOD = find_child("Hood")
@onready var SYNCHRONIZER = $Synchronizer
@onready var PARTS = $Parts
@onready var CRASH_SOUNDS = $CrashSounds
@onready var STORAGE = $Storage # The trunk or the crate
@onready var ELECTRICITY = $Electricity
@onready var LIGHTS = $Lights
@onready var MOTHS = $Moths # The ones that sit on the headlights
@onready var BAT_GRIP = $BatGrip # The bat's feet are here when it carries the vehicle

func _ready():
	set_physics_process(false) # The car is frozen until everyone is here
	Network.everyone_loaded.connect(start)
	multiplayer.peer_disconnected.connect(player_left)

func start():
	send_movement()
	SYNCHRONIZER.public_visibility = true # Now it can send to the others
	ENGINE_SOUND.play() # They always play from now on, but they are paused when they are turned off
	HORN_SOUND.play()
	set_physics_process(true)
	control_from(1)

func _physics_process(delta: float) -> void:
	if is_resting():
		return
	if not open_doors.is_empty():
		wake_up() # So it also stays awake while the door closes
	if carried_by != null:
		hang_from_bat()
	elif is_multiplayer_authority():
		control_car(delta)
		send_movement()
	else:
		follow_network(delta)

	stun_time -= delta
	handbrake_on = handbrake_locked or handbrake_held
	engine_sound(delta)
	HORN_SOUND.stream_paused = not is_on("Horn")
	move_wiper(delta)
	move_hood(delta)

func control_car(delta : float):
	speed = linear_velocity.dot(-global_basis.z)
	get_input()
	steer(delta)
	park(delta)
	if sleeping:
		return

	change_gear(delta)
	drive(delta)
	stabilize()

# It is parked, nobody has used it for a while and everything is turned off, so its scripts can rest too
func is_resting() -> bool:
	if not is_multiplayer_authority() or carried_by != null or stun_time > 0:
		return false
	if driver != 0 or passenger != 0 or not open_doors.is_empty():
		return false
	if has_light_on() or is_on("Wiper") or is_on("Horn"):
		return false
	return sleeping and _still_time > 5.0

# ---- Multiplayer ----

# Runs for everyone when someone sits down behind the wheel, or leaves it (0).
# When nobody drives, the car stays with the last driver, so it can roll on
func set_driver(id : int):
	driver = id
	switches["Engine"] = id != 0 # The engine starts and stops by itself
	if id != 0:
		switches["Lights"] = true
		control_from(id)

# One computer moves the car, and that is the driver's, so the car reacts at once. On the others it just follows.
# It still has its weight there, so if you hit your friend's Vespa with the car, the Vespa flies away and you only feel a bump
func control_from(id : int):
	set_multiplayer_authority(id)
	freeze = false
	gravity_scale = 1.0 if is_multiplayer_authority() else 0.0 # When it follows, the height comes from the driver's computer
	if is_multiplayer_authority():
		linear_velocity = network_velocity
		angular_velocity = network_spin

func player_left(id : int):
	if id == get_multiplayer_authority():
		control_from(1) # The host takes over

func send_movement():
	network_position = global_position
	network_rotation = quaternion
	network_velocity = linear_velocity
	network_spin = angular_velocity

# The position only comes 20 times a second. In between, the car keeps moving with the same speed.
# This only changes its speed and never moves it directly, so it can still be pushed by the other cars
func follow_network(delta : float):
	network_position += network_velocity * delta
	if global_position.distance_to(network_position) > 5.0:
		global_position = network_position # It got stuck behind something the real one drove past
	var new_velocity = network_velocity + (network_position - global_position) * network_smoothing
	linear_velocity = linear_velocity.lerp(new_velocity, network_smoothing * 2 * delta)

	var turn = network_rotation * quaternion.inverse() # What is left to turn
	if turn.w < 0:
		turn = -turn # The same turn, but the short way around
	var new_spin = network_spin + turn.get_axis() * turn.get_angle() * network_smoothing
	angular_velocity = angular_velocity.lerp(new_spin, network_smoothing * 2 * delta)

@rpc("any_peer", "call_local")
func lock_handbrake(on : bool):
	handbrake_locked = on

# ---- Carried by the bat ----

# The bat calls these two on everyone's computer
func get_carried(bat : CharacterBody3D):
	carried_by = bat
	remove_cables()

func get_dumped():
	carried_by = null
	freeze = false
	handbrake_locked = true # So it doesn't roll down from the pile
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	send_movement()
	wake_up()

# It is frozen, and every computer places it under the bat
func hang_from_bat():
	freeze = true
	throttle = 0.0
	rpm = idle_rpm
	for wheel in WHEELS: # They hang down in the air
		wheel.compression = 0.0
		wheel.is_slipping = false
		wheel.spin = 0.0
	global_transform = carried_by.global_transform * BAT_GRIP.transform.affine_inverse()
	linear_velocity = carried_by.velocity # You keep this speed if you jump out
	send_movement()

# ---- Switches ----

# Everyone in the car can use the switches in the book
@rpc("any_peer", "call_local")
func turn_switch(switch_name : String, on : bool):
	switches[switch_name] = on
	wake_up()

func is_on(switch_name : String) -> bool:
	return switches[switch_name] and switch_works(switch_name) and stun_time <= 0

# The police come when they see a light
func has_light_on() -> bool:
	return is_on("Lights")

func switch_works(switch_name : String) -> bool:
	return SWITCH_PARTS[switch_name].all(PARTS.has_part)

# When you turn it off, it finishes the last wipe first
func move_wiper(delta : float):
	if is_on("Wiper") or _wiper_timer > 0:
		_wiper_timer += delta
	if _wiper_timer > WIPER_TIME:
		_wiper_timer = 0.0
	WIPER.get_child(0).rotation_degrees.z = -WIPER_ANGLE * sin(PI * _wiper_timer / WIPER_TIME)

# The hood turns around its back edge, next to the windshield. On the Vespa it is on the side, and turns around the bottom
func move_hood(delta : float):
	var model = HOOD.get_child(0)
	var angle = -HOOD_ANGLE if switches["Open hood"] else 0.0
	model.rotation_degrees.x = move_toward(model.rotation_degrees.x, angle, HOOD_SPEED * delta)
	var hinge = Vector3(0, 0, model.get_aabb().position.z)
	model.position = hinge - model.basis * hinge # Moves it back, so the hinge stays in the same place

@rpc("any_peer", "call_local")
func remove_cables():
	if cables != null:
		cables.remove()

# ---- Missing parts ----

func engine_works() -> bool:
	return PARTS.has_part("Engine") and PARTS.has_part("Battery") and stun_time <= 0

# The car can drive without one wheel, but the Vespa needs both
func has_enough_wheels() -> bool:
	var missing_wheels = 0
	for wheel in WHEELS:
		if wheel.is_missing():
			missing_wheels += 1
	return missing_wheels < WHEELS.size() / 2.0

func has_power() -> bool:
	if not PARTS.has_part("Radiator") and abs(speed) > overheat_speed:
		return false
	return is_on("Engine") and has_enough_wheels()

# A parked car sleeps, so it has to wake up when it gets a new wheel
func wake_up():
	_still_time = 0.0

# ---- Driving ----

func get_input():
	throttle = 0.0
	brake = 0.0
	steering_input = 0.0

	if driver == multiplayer.get_unique_id():
		throttle = Input.get_action_strength("Throttle")
		brake = Input.get_action_strength("Brakes")
		steering_input = Input.get_axis("Steer Right", "Steer Left")
		# Only works while the car is moving. To park, you have to pull the lever with E
		if Input.is_action_just_pressed("Handbrake") and linear_velocity.length() > 1.0:
			handbrake_held = true

	if driver != multiplayer.get_unique_id() or not Input.is_action_pressed("Handbrake"):
		handbrake_held = false

	# In reverse, the brake pedal drives and the throttle pedal brakes
	if gear == -1:
		var old_throttle = throttle
		throttle = brake
		brake = old_throttle

func steer(delta : float):
	if not PARTS.has_part("SteeringWheel"):
		steering_input = 0.0
	var steering_change = steering_speed / max(abs(speed), 1.0) * delta
	steering = move_toward(steering, steering_input, steering_change)

	# Find the angle between where the car points, and where it is moving
	var slide_angle = 0.0
	if speed > 3.0:
		slide_angle = atan2(-linear_velocity.dot(global_basis.x), speed)

	# Turn the wheels less at high speed, so the front tires keep their grip
	var angle = steering * deg_to_rad(max_steering_angle) / (1.0 + abs(speed) * high_speed_steering)
	angle += slide_angle * countersteer_assist
	for wheel in FRONT_WHEELS:
		wheel.rotation.y = angle

# A parked car goes to sleep, so it doesn't slowly slide down the hill.
# It wakes up when something hits it, or when you try to drive
func park(delta : float):
	if handbrake_on and throttle == 0 and linear_velocity.length() < 0.1:
		_still_time += delta
	else:
		_still_time = 0.0
	sleeping = _still_time > 1.0
	SYNCHRONIZER.replication_interval = 1.0 if sleeping else 0.05 # A parked car has almost nothing to tell the others

func change_gear(delta : float):
	# Wait until the last gear change is done
	_shift_timer -= delta
	if _shift_timer > 0:
		return

	var old_gear = gear
	if gear == -1:
		if brake > 0 and speed > -1.0:
			gear = 1
	elif gear == 1 and brake > 0 and speed < 1.0:
		gear = -1
	elif gear < gear_ratios.size() and get_rpm_in_gear(gear) > shift_up_rpm:
		gear += 1
	elif gear > 1 and get_rpm_in_gear(gear - 1) < shift_down_rpm:
		gear -= 1

	if gear != old_gear:
		_shift_timer = shift_time

func get_gear_ratio(of_gear : int) -> float:
	if of_gear == -1:
		return -reverse_ratio * final_drive
	return gear_ratios[of_gear - 1] * final_drive

# The rpm the engine would have in a gear, at the speed the car is driving
func get_rpm_in_gear(of_gear : int) -> float:
	return speed / BACK_WHEELS[0].radius * get_gear_ratio(of_gear) * RADIANS_TO_RPM

func drive(delta : float):
	# The back wheels are connected, so they always spin at the same speed
	var spin = 0.0
	for wheel in BACK_WHEELS:
		spin += wheel.spin / BACK_WHEELS.size()
	for wheel in BACK_WHEELS:
		wheel.spin = spin

	# The engine is connected to the back wheels through the gears
	rpm = max(spin * get_gear_ratio(gear) * RADIANS_TO_RPM, idle_rpm)

	var torque = 0.0
	# No power while changing gear, or when the engine spins too fast
	if _shift_timer <= 0 and rpm < max_rpm and has_power():
		torque = torque_curve.sample(rpm / max_rpm) * max_torque * throttle
	if rpm > idle_rpm:
		torque -= rpm * engine_drag

	var wheel_torque = torque * get_gear_ratio(gear) / BACK_WHEELS.size()
	var front_brake = brake * front_brake_torque
	var rear_brake = brake * rear_brake_torque

	# The handbrake locks the back wheels. With throttle, it makes them spin instead
	var grip = back_grip
	if handbrake_on:
		if throttle > 0:
			grip = wheelspin_grip
		else:
			rear_brake += handbrake_torque
			front_brake = max(front_brake, handbrake_front_torque)
		# Hold the car when it is almost still, so you can't drive away with the handbrake on
		if linear_velocity.length() < 3.0:
			front_brake = front_brake_torque

	for wheel in FRONT_WHEELS:
		wheel.drifting = handbrake_on # It only drifts when the handbrake is on
		wheel.update_wheel(0.0, front_brake, delta)
	for wheel in BACK_WHEELS:
		wheel.drifting = handbrake_on
		wheel.grip_multiplier = grip
		wheel.update_wheel(wheel_torque, rear_brake, delta)

func stabilize():
	# Air resistance. The car and the Vespa add their own way to stay upright
	apply_central_force(-linear_velocity * linear_velocity.length() * air_drag)

# Stops it from spinning around when it slides sideways
func stop_spin():
	if speed > 1.0:
		var slide = 1.0 - speed / linear_velocity.length() # 0 is straight ahead, 1 is sideways
		apply_torque(-global_basis.y * angular_velocity.y * slide * anti_spin)

func engine_sound(delta : float):
	if is_on("Engine"):
		if _engine_time == 0:
			ENGINE_STARTS.play()
		_engine_time += delta
	else:
		if _engine_time > 0:
			ENGINE_STARTS.stop()
			if not switches["Engine"]: # Otherwise it has no power, and Electricity.gd plays another sound
				ENGINE_STOPS.play()
		_engine_time = 0.0

	var start_volume = clamp(_engine_time - starter_time, 0.0, 1.0) # It fades in while the sound of the starter fades out
	play_engine((volume + throttle * volume) * start_volume, delta)

# The Vespa only has one loop. The cars have more of them, so they do this in their own way in car.gd
func play_engine(engine_volume : float, _delta : float):
	ENGINE_SOUND.stream_paused = engine_volume == 0
	ENGINE_SOUND.pitch_scale = lerp(lowest_pitch, highest_pitch, max(rpm, idle_rpm) / max_rpm)
	if engine_volume > 0:
		ENGINE_SOUND.volume_linear = engine_volume
		ENGINE_SOUND.max_db = ENGINE_SOUND.volume_db # So you can also hear the throttle when you sit right next to it

# Fences are also bushes, they just look different
func _on_bush_detector_area_entered(bush : Area3D):
	bush.hit_by_car(self)

func _on_bush_detector_body_entered(player : CharacterBody3D):
	player.hit_by_car(self)
