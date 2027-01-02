extends Node

# Films the game, and saves the funny moments. When the game is over, everyone watches the best ones (Replay.gd).
# It is not a real video, because that would cost a lot of FPS. It only remembers where everything was, 20 times a second,
# and which sounds were playing. Replay.gd puts everything back there, and films it from the trees.
#
# The host decides what is funny, and save_clip tells the others. Each thing that happens gives points,
# and things that happen close to each other add up. Everyone saves the clip from their own computer.
# To make something new count, add it to one of the look_at functions, and call add_points

const THINGS = ["Car", "Policeman", "ThinOne", "Bat", "Player", "Part"] # Everything in these groups is filmed. The doll is a part
const MONSTERS = ["Policeman", "ThinOne", "Bat", "Doll"]
const PICTURES_PER_SECOND = 20.0
const CLIP_TIME = 15.0 # Seconds
const POINT_TIME = 7.0 # The biggest thing happens this long before the clip ends, so the first 8 seconds lead up to it
const TIME_AFTER = 2.0 # If it was only a chase, the clip ends when it has been over for this long
const SAME_PLACE = 30.0 # Things that happen closer to each other than this are in the same clip
const CAR_LENGTH = 6.0 # Two cars that crash into each other are closer than this. It is measured from the middle of them
const RAMP_WIDTH = 5.0
const RAMP_LENGTH = 11.0 # Meters. It is 7, but the car has to get all the way over the end before it is in the air
const WAIT_TIME = 0.5 # Your friends' computers are a bit behind. Without this break, the same crash could count twice

@export var clip_count : int = 5 # Only the best clips are saved
@export var film_distance : float = 60.0 # Things further away than this from all the players are not filmed
@export var picture_distance : float = 10.0 # Players and monsters are in the picture when they are this close to what happens. The camera zooms out to show them

@export_group("What is funny")
@export var fewest_points : float = 25.0 # Moments with fewer points than this are boring
@export var player_points : float = 20.0 # For each player close to the moment, also the ones who just drive

@export_subgroup("Monsters")
@export var saved_points : float = 150.0 # Got away after a monster caught them
@export var caught_points : float = 100.0
@export var doll_points : float = 80.0 # She jumped on a face
@export var doll_move_points : float = 10.0 # Each time she moves to a new place on a car
@export var slow_damage_points : float = 7.0 # For each second the doll is on a face, or the Thin One drags someone
@export var tazed_points : float = 60.0 # Also when you sit in a car
@export var hit_police_points : float = 90.0 # A car knocked a policeman over
@export var hit_police_car_points : float = 100.0 # Someone crashed into the police car
@export var emp_points : float = 50.0 # The EMP killed the battery while someone sat in the car
@export var near_miss_points : float = 50.0 # A monster almost got someone
@export var near_miss_distance : float = 4.0 # How close a monster who hunts you has to be. The policeman aims his tazer from here
@export var escape_distance : float = 8.0 # How far away you have to get after that
@export var chase_points : float = 10.0 # For each second the police chase a car
@export var chase_distance : float = 25.0 # But only when they are closer than this
@export var chase_speed : float = 5.0 # And when both cars drive faster than this, in m/s
@export var monster_points : float = 5.0 # For each second a monster is in the picture. It is added in the end, like the players
@export var bat_chase_points : float = 10.0 # For each second the bat hunts a player
@export var bat_chase_distance : float = 30.0 # But only when it is closer than this
@export var clawed_points : float = 50.0 # The bat hit someone. The damage also gives points
@export var stolen_points : float = 80.0 # The bat took a vehicle with someone in it
@export var stolen_close_points : float = 50.0 # The bat took an empty vehicle, but someone was close to it
@export var flying_points : float = 5.0 # For each second someone sits in the vehicle while it flies away
@export var moth_points : float = 10.0 # The moths attached to a vehicle with someone in it. It counts once in a moment

@export_subgroup("Accidents")
@export var death_points : float = 60.0
@export var knocked_over_points : float = 30.0 # A car hit you, or you hit something on the rollerblades
@export var thrown_out_points : float = 30.0 # Fell or jumped out of a moving car
@export var crash_points : float = 1.5 # For each m/s the car lost. A skater who holds on to the car gets the same
@export var big_damage : float = 10.0 # You have to lose more HP than this at once
@export var damage_points : float = 0.5 # For each HP
@export var long_airtime : float = 1.0 # Seconds a car has to be in the air
@export var airtime_points : float = 20.0 # For each second
@export var ramp_points : float = 10.0 # Someone flew over the end of a ramp, in a vehicle or on rollerblades
@export var long_skater_airtime : float = 0.7 # The same for a player on rollerblades. A normal jump is about 0.5
@export var skater_airtime_points : float = 5.0

var clips = [] # The best one is first
var _pictures = [] # Where everything was in the last seconds
var _picture_timer : float = 0.0
var _models = {} # The models inside each thing, so we don't have to find them every time
var _models_without_moths = {} # The same for the vehicles, but without the moths, because they are hidden most of the time
var _sounds = {} # The same for the sounds. New sounds inside the things are saved by themselves

# Only the host uses these
var _moments = [] # What is happening right now
var _players_before = {} # How each player was the last time we looked
var _waits = {} # Seconds until we look at each player again
var _airtimes = {} # Seconds each car and skater has been in the air
var _grips = {} # The car each skater held on to last, and how many seconds ago it was
var _dead_batteries = {} # If the battery in each car was dead in the last frame
var _moths = {} # If each car had moths in the last frame
var _moth_timer : float = 0.0 # Seconds until moths can give points again
var _police_car_timer : float = 0.0 # The same for the police car, because one crash is often many hits
var _fallen_police = {} # If each policeman lay on the ground in the last frame
var _doll_places = {} # Where each doll was in the last frame
var _near_misses = {} # The player each monster almost has right now
var _emp_targets = {} # The car each police car charged its EMP for in the last frame

func _ready():
	set_physics_process(false) # It starts when everyone is here
	Network.everyone_loaded.connect(set_physics_process.bind(true))
	for bat in get_tree().get_nodes_in_group("Bat"):
		bat.clawed.connect(add_points.bind(clawed_points))
		bat.stole.connect(vehicle_stolen)

func _physics_process(delta: float) -> void:
	_picture_timer += delta
	if _picture_timer > 1 / PICTURES_PER_SECOND:
		_picture_timer -= 1 / PICTURES_PER_SECOND
		_pictures.append(take_picture())
		if _pictures.size() > CLIP_TIME * PICTURES_PER_SECOND:
			_pictures.pop_front()

	if multiplayer.is_server():
		_moth_timer -= delta
		_police_car_timer -= delta
		for player in get_tree().get_nodes_in_group("Player"):
			look_at_player(player, delta)
			look_at_skater(player, delta)
		for car in get_tree().get_nodes_in_group("Car"):
			look_at_car(car, delta)
		for police in get_tree().get_nodes_in_group("Police"):
			look_at_chase(police, delta)
			look_at_emp(police)
		for man in get_tree().get_nodes_in_group("Policeman"):
			look_at_policeman(man)
			look_at_near_miss(man)
		for thin_one in get_tree().get_nodes_in_group("ThinOne"):
			look_at_near_miss(thin_one)
		for bat in get_tree().get_nodes_in_group("Bat"):
			look_at_near_miss(bat)
			look_at_bat_chase(bat, delta)
		for doll in get_tree().get_nodes_in_group("Doll"):
			look_at_doll(doll)
			look_at_doll_jump(doll)
		finish_moments(delta)

# ---- Filming ----

func take_picture() -> Dictionary:
	var picture = {}
	for group in THINGS:
		for thing in get_tree().get_nodes_in_group(group):
			if not thing in _models:
				_models[thing] = find_models(thing)
				if thing.is_in_group("Car"):
					_models_without_moths[thing] = _models[thing].filter(func(model): return not thing.MOTHS.SWARM.is_ancestor_of(model))
				_sounds[thing] = thing.find_children("*", "AudioStreamPlayer3D", true, false)
			if is_near_player(thing):
				picture[thing] = get_pose(thing)
	return picture

func is_near_player(thing : Node3D) -> bool:
	for player in get_tree().get_nodes_in_group("Player"):
		if player.global_position.distance_to(thing.global_position) < film_distance:
			return true
	return false

# Everything you can see, and the nodes they are inside. Not the hands in front of your own camera, or the neck they are on.
# You can't see your own belt when you walk, so the replay decides that it is visible (show_whole_body in PlayerAnimation.gd)
func find_models(thing : Node3D) -> Array:
	return thing.find_children("*", "Node3D", true, false).filter(func(node):
		if thing.is_in_group("Player"):
			if node == thing.CAMERA_POSITION or thing.CAMERA_POSITION.is_ancestor_of(node) or node == thing.PLAYER_ANIMATION.BELT:
				return false
		return node is VisualInstance3D or not node.find_children("*", "VisualInstance3D", true, false).is_empty())

func get_pose(thing : Node3D) -> Dictionary:
	var models = _models[thing]
	if thing.is_in_group("Car") and not thing.MOTHS.is_attached:
		models = _models_without_moths[thing]
	var pose = {"place": thing.global_transform, "models": models, "places": [], "visible": [], "bones": [], "sounds": get_sounds(thing)}
	for model in models:
		pose.places.append(model.transform)
		pose.visible.append(model.visible)
		if model is Skeleton3D:
			for bone in model.get_bone_count():
				pose.bones.append(model.get_bone_pose(bone))
	return pose

# The sounds that play right now. A sound gets a new id each time it is played, so we can see if it started again
func get_sounds(thing : Node3D) -> Dictionary:
	var sounds = {}
	for sound in _sounds[thing]:
		if sound.playing and not sound.stream_paused:
			sounds[sound] = {"id": sound.get_stream_playback().get_instance_id(), "time": sound.get_playback_position(),
				"place": sound.global_position, "volume": sound.volume_linear, "max_db": sound.max_db, "pitch": sound.pitch_scale}
	return sounds

# ---- What is funny. Only the host does this ----

func look_at_player(player : CharacterBody3D, delta : float):
	if player.caught_by != null:
		add_points(player, 0.0) # 0 means that the clip waits until we know how it ends
	if (player.doll != null or player.is_dragged) and not player.is_dead:
		add_points(player, slow_damage_points * delta)
	_waits[player] = _waits.get(player, 0.0) - delta
	if _waits[player] > 0:
		return

	var before = _players_before.get(player)
	var is_tazed = player.is_tazed or (player.driving and player.car.stun_time > 0)
	_players_before[player] = {"health": player.health, "driving": player.driving, "is_down": player.is_down,
		"is_tazed": is_tazed, "caught_by": player.caught_by, "doll": player.doll}
	if before == null:
		return

	var points = 0.0
	if before.health - player.health > big_damage:
		points += (before.health - player.health) * damage_points
	if player.is_dead and before.health > 0:
		points += death_points
	if player.is_down and before.driving:
		points += thrown_out_points
	elif player.is_down and not before.is_down and before.caught_by == null: # You also fall when a monster lets go of you
		points += knocked_over_points
	if is_tazed and not before.is_tazed:
		points += tazed_points
	if player.doll != null and before.doll == null:
		points += doll_points
	if player.caught_by != null and before.caught_by == null:
		points += caught_points
	if player.caught_by == null and before.caught_by != null and not player.is_dead:
		points += saved_points

	if points > 0:
		add_points(player, points)
		_waits[player] = WAIT_TIME

func look_at_skater(player : CharacterBody3D, delta : float):
	var is_skating = player.SKATING.rollerblades != null and not player.driving and not player.is_down and player.caught_by == null
	count_airtime(player, is_skating and player._floor_timer < 0, long_skater_airtime, skater_airtime_points, delta)

	if player.SKATING.vehicle != null:
		_grips[player] = {"car": player.SKATING.vehicle, "time": 0.0}
	elif player in _grips:
		_grips[player].time += delta

func look_at_car(car : RigidBody3D, delta : float):
	if not car in _airtimes:
		car.get_node("Damage").crash.connect(car_crashed.bind(car))
	if car.carried_by != null and has_player(car):
		add_points(car, flying_points * delta)
	count_airtime(car, is_in_air(car) and car.carried_by == null, long_airtime, airtime_points if has_player(car) else 0.0, delta)

	var is_dead = car.PARTS.battery_is_dead
	if is_dead and not _dead_batteries.get(car, true) and has_player(car):
		add_points(car, emp_points)
	_dead_batteries[car] = is_dead

	# They only count once in the time a clip takes, so two cars with moths can't give points to the same one
	var has_moths = car.MOTHS.is_attached
	if has_moths and not _moths.get(car, false) and has_player(car) and _moth_timer <= 0:
		add_points(car, moth_points)
		_moth_timer = CLIP_TIME
	_moths[car] = has_moths

# The points come when they land
func count_airtime(star : Node3D, is_flying : bool, long_time : float, points : float, delta : float):
	var airtime = _airtimes.get(star, 0.0)
	_airtimes[star] = airtime + delta if is_flying else 0.0
	if is_flying and airtime == 0 and points > 0 and is_on_ramp(star):
		add_points(star, ramp_points)
	if not is_flying and airtime > long_time and points > 0:
		add_points(star, airtime * points)

func is_on_ramp(star : Node3D) -> bool:
	for ramp in get_tree().get_nodes_in_group("Ramp"):
		var place = ramp.to_local(star.global_position) # The ramp starts at 0 and goes forward, and that is -z
		if abs(place.x) < RAMP_WIDTH / 2 and place.z < 0 and place.z > -RAMP_LENGTH and abs(place.y) < RAMP_WIDTH:
			return true
	return false

# You often lose your grip in the crash, so it also counts if you held on just before it
func car_crashed(crash_speed : float, car : RigidBody3D):
	if has_player(car):
		add_points(car, crash_speed * crash_points)
		if is_next_to_police_car(car) and _police_car_timer <= 0:
			add_points(car, hit_police_car_points)
			_police_car_timer = 2.0
	for player in _grips:
		if is_instance_valid(player) and _grips[player].time < 1.0 and _grips[player].car == car:
			add_points(player, crash_speed * crash_points)

# Not if a player has stolen it. Then it is just a normal car
func is_next_to_police_car(car : RigidBody3D) -> bool:
	for police in get_tree().get_nodes_in_group("Police"):
		if police != car and not has_player(police) and police.global_position.distance_to(car.global_position) < CAR_LENGTH:
			return true
	return false

func look_at_chase(police : RigidBody3D, delta : float):
	var car = police.chased
	if car == null or not has_player(car) or police.global_position.distance_to(car.global_position) > chase_distance:
		return
	if police.linear_velocity.length() > chase_speed and car.linear_velocity.length() > chase_speed:
		add_points(car, chase_points * delta)

# From it has taken off and until it has taken a vehicle or given up
func look_at_bat_chase(bat : CharacterBody3D, delta : float):
	var victim = bat._victim
	if not bat.state in [bat.HUNT, bat.SWOOP, bat.CLAW, bat.STEAL] or not is_instance_valid(victim) or victim.is_dead:
		return
	if bat.global_position.distance_to(victim.global_position) < bat_chase_distance:
		add_points(victim, bat_chase_points * delta)

func vehicle_stolen(car : RigidBody3D):
	if has_player(car):
		add_points(car, stolen_points)
	elif find_close_player(car) != null:
		add_points(car, stolen_close_points)

# Only cars can knock him over
func look_at_policeman(man : CharacterBody3D):
	var has_fallen = man.state == man.KNOCKED_OVER
	if has_fallen and not _fallen_police.get(man, false):
		add_points(man, hit_police_points)
	_fallen_police[man] = has_fallen

# When she is on a car, she is inside one of the markers for her poses. She gets a new one each time she moves
func look_at_doll(doll : RigidBody3D):
	var place = doll.get_parent()
	if doll._car != null and place != _doll_places.get(doll):
		add_points(doll, doll_move_points)
	_doll_places[doll] = place

# A car that lies on its roof is not in the air
func is_in_air(car : RigidBody3D) -> bool:
	return not car.WHEELS.any(func(wheel): return wheel.is_colliding()) and car.get_colliding_bodies().is_empty()

# The police have the number -1
func has_player(car : RigidBody3D) -> bool:
	return car.driver > 0 or car.passenger > 0

# He came close to the player he hunts, but they got away from him before he could grab them
func look_at_near_miss(monster : CharacterBody3D):
	var victim = monster._victim
	if is_instance_valid(victim) and monster.global_position.distance_to(victim.global_position) < near_miss_distance:
		_near_misses[monster] = victim

	var player = _near_misses.get(monster)
	if not is_instance_valid(player) or player.is_dead or player.is_down or player.is_tazed or player.caught_by != null:
		_near_misses.erase(monster)
	elif monster.global_position.distance_to(player.global_position) > escape_distance:
		add_points(player, near_miss_points)
		_near_misses.erase(monster)

# They got out of the car while she jumped, so she missed
func look_at_doll_jump(doll : RigidBody3D):
	if doll.state == doll.JUMP:
		_near_misses[doll] = doll._victim
	elif doll in _near_misses:
		if doll.state == doll.FLY and is_instance_valid(_near_misses[doll]):
			add_points(_near_misses[doll], near_miss_points)
		_near_misses.erase(doll)

# They turned everything off in time, so the EMP didn't hit them, and the police don't chase them
func look_at_emp(police : RigidBody3D):
	var car = _emp_targets.get(police)
	if car != null and police._suspect == null and police.chased == null and not car.PARTS.battery_is_dead and has_player(car):
		add_points(car, near_miss_points)
	_emp_targets[police] = police._suspect

# The star is the one who got the most points at once. The time starts over each time something bigger happens,
# so the biggest thing is always 8 seconds into the clip
func add_points(star : Node3D, points : float):
	for moment in _moments:
		if is_instance_valid(moment.star) and moment.star.global_position.distance_to(star.global_position) < SAME_PLACE:
			moment.points += points
			moment.quiet_time = 0.0
			if points > moment.most_points or points == 0 or is_only_chase(moment):
				moment.time = 0.0
			if points > moment.most_points:
				moment.most_points = points
				moment.star = star
			return
	_moments.append({"star": star, "points": points, "most_points": points, "time": 0.0, "whole_time": 0.0, "quiet_time": 0.0, "monster_time": 0.0, "player": null})

# The things that give points each second only give a tiny bit at a time
func is_only_chase(moment : Dictionary) -> bool:
	return moment.most_points < 1

func finish_moments(delta : float):
	for moment in _moments.duplicate():
		# A long chase doesn't fit in a clip, so the oldest points disappear while we wait for how it ends
		if moment.time == 0 and moment.whole_time > POINT_TIME:
			moment.points -= moment.points * delta / POINT_TIME
		moment.time += delta
		moment.whole_time += delta
		moment.quiet_time += delta
		if is_instance_valid(moment.star):
			if is_near_monster(moment.star):
				moment.monster_time += delta
			var player = find_close_player(moment.star)
			if player != null:
				moment.player = player
		if moment.time > POINT_TIME or (is_only_chase(moment) and moment.quiet_time > TIME_AFTER):
			finish_moment(moment)

func is_near_monster(star : Node3D) -> bool:
	for group in MONSTERS:
		for monster in get_tree().get_nodes_in_group(group):
			if monster.is_visible_in_tree() and monster.global_position.distance_to(star.global_position) < picture_distance:
				return true
	return false

# The closest one. It is null if nobody is in the picture
func find_close_player(star : Node3D) -> CharacterBody3D:
	var closest = null
	var distance = picture_distance
	for player in get_tree().get_nodes_in_group("Player"):
		if player.global_position.distance_to(star.global_position) < distance:
			closest = player
			distance = player.global_position.distance_to(star.global_position)
	return closest

# There always has to be a player in the clip
func is_worth_saving(moment : Dictionary) -> bool:
	return moment.points > fewest_points and is_instance_valid(moment.player)

# The camera follows the player who was closest to what happened
func finish_moment(moment : Dictionary):
	_moments.erase(moment)
	if is_worth_saving(moment):
		var points = moment.points + count_players(moment.player) * player_points
		points += min(moment.monster_time, POINT_TIME) * monster_points
		save_clip.rpc(moment.player.get_path(), points)

# When the host ends the game early (EscapeMenu.gd), so you also see what happened just before
func finish_all_moments():
	for moment in _moments.duplicate():
		finish_moment(moment)

func has_footage() -> bool:
	return not clips.is_empty() or _moments.any(is_worth_saving)

func count_players(star : Node3D) -> int:
	var count = 0
	for player in get_tree().get_nodes_in_group("Player"):
		if player.global_position.distance_to(star.global_position) < SAME_PLACE:
			count += 1
	return count

# Runs for everyone. Saves the last seconds
@rpc("call_local")
func save_clip(star_path : NodePath, points : float):
	clips.append({"star": get_node_or_null(star_path), "points": points, "pictures": _pictures.duplicate()})
	clips.sort_custom(func(a, b): return a.points > b.points)
	if clips.size() > clip_count:
		clips.pop_back()
