extends Node3D

# Plays the sounds when the vehicle hits something. They are all here on the vehicle, because the bushes and the fences
# disappear when you hit them. Each of the sounds picks a random variation

const QUIETEST = 0.3 # How loud the slowest crash is. 1 is full volume
const BIG_CRASH_SPEED = 14.0 # Crashes faster than this (50 km/h) use the big sound

@onready var CAR = get_parent()
@onready var DAMAGE = $"../Damage"
@onready var SMALL_CRASH = $SmallCrash
@onready var BIG_CRASH = $BigCrash
@onready var PART_BREAKS_OFF = $PartBreaksOff
@onready var BUSH_BREAKS = $BushBreaks # Bush.gd plays these two
@onready var FENCE_BREAKS = $FenceBreaks
@onready var SIGN_HIT = $SignHit # Sign.gd plays this
@onready var HIT_PERSON = $HitPerson

func _ready():
	DAMAGE.crash.connect(crash)
	DAMAGE.big_crash.connect(big_crash)

# The Damage node calls these two on everyone's computer. The speed is in meters per second
func crash(crash_speed : float):
	if crash_speed > BIG_CRASH_SPEED:
		BIG_CRASH.play()
	else:
		SMALL_CRASH.volume_linear = lerp(QUIETEST, 1.0, crash_speed / BIG_CRASH_SPEED)
		SMALL_CRASH.play()

# Someone flies out. Then it is always a big crash
func big_crash(_crash_velocity : Vector3):
	if not BIG_CRASH.playing:
		BIG_CRASH.play()

# CarParts.gd calls this when a crash throws parts off. It only plays once, no matter how many parts
@rpc("call_local")
func part_breaks_off():
	PART_BREAKS_OFF.play()

# The player or the policeman who was hit calls this
@rpc("any_peer", "call_local")
func hit_person():
	HIT_PERSON.play()
