extends CanvasLayer

# Saves what you see and hear as a video file. Replay.gd uses it to save the clips from the wildlife cameras.
#
# Godot can't make videos while you play, so this writes the file by itself. It makes an AVI file, because they are simple:
# Each frame is a normal JPG picture, and the sound is just a lot of numbers. They are put in the file in small pieces
# (chunks), one after the other, while the clip plays. In the end there is a list of where each chunk is.
# The sound decides how many frames there should be, so the sound and the picture always fit together

const FOLDER = "Wildlife Cameras" # It is inside your Videos folder
const FRAMES_PER_SECOND = 30
const HEIGHT = 720 # Pixels. The video is never bigger than this
const JPG_QUALITY = 0.75
const SOUND_BLOCK = 512 # Godot mixes this many sound samples at a time
const BYTES_PER_SAMPLE = 4 # 16 bits for each ear
const TEXT_TIME = 4.0 # Seconds you can read that the video is saved

var is_saving : bool = false
var _file : FileAccess
var _size : Vector2i # Of the picture
var _microphone : AudioEffectCapture # Hears everything the game plays
var _chunks = [] # The name, place and size of each one
var _frame_count : int = 0
var _sample_count : int = 0

@onready var TEXT = $Text

func _ready():
	TEXT.hide()
	set_process(false)

# If you leave the game while it saves, you still get the first part
func _exit_tree():
	finish()

func start():
	var folder = OS.get_system_dir(OS.SYSTEM_DIR_MOVIES).path_join(FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var time = Time.get_datetime_string_from_system(false, true).replace(":", ".") # A file name can't have : in it
	_file = FileAccess.open(folder.path_join("Wildlife Camera " + time + ".avi"), FileAccess.WRITE)
	if _file == null:
		show_text("COULDN'T SAVE THE VIDEO")
		return

	is_saving = true
	_chunks.clear()
	_frame_count = 0
	_sample_count = 0
	_size = get_viewport().get_texture().get_size()
	if _size.y > HEIGHT:
		_size = Vector2i(_size.x * HEIGHT / _size.y, HEIGHT)
	_size = _size / 2 * 2 # Some video players can't show sizes that are odd numbers
	write_header() # It is written again when we know how long the video is
	TEXT.text = "REC"
	TEXT.show()

	await RenderingServer.frame_post_draw # Otherwise the first frame is from before we started
	if is_saving:
		_microphone = AudioEffectCapture.new()
		_microphone.buffer_length = 4.0 # Seconds it can remember, if the game is slow
		AudioServer.add_bus_effect(0, _microphone)
		set_process(true)

func _process(_delta: float) -> void:
	save_sound()
	# If the game is slow, the same picture is saved more than once
	var missing_frames = _sample_count * FRAMES_PER_SECOND / int(AudioServer.get_mix_rate()) - _frame_count
	if missing_frames > 0:
		var picture = get_picture()
		for i in missing_frames:
			write_chunk("00dc", picture)
		_frame_count += missing_frames

func finish():
	if not is_saving:
		return
	is_saving = false
	set_process(false)
	if _microphone != null:
		for i in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0, i) == _microphone:
				AudioServer.remove_bus_effect(0, i)
				break
		_microphone = null
	write_chunk_list()
	write_header()
	_file.close()
	show_text("SAVED IN VIDEOS / " + FOLDER.to_upper())

func show_text(text : String):
	TEXT.text = text
	TEXT.show()
	if is_inside_tree():
		await get_tree().create_timer(TEXT_TIME).timeout
		if not is_saving:
			TEXT.hide()

func get_picture() -> PackedByteArray:
	var image = get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	if image.get_size() != _size:
		image.resize(_size.x, _size.y, Image.INTERPOLATE_BILINEAR)
	return image.save_jpg_to_buffer(JPG_QUALITY)

# With surround sound there are more than two speakers, and Godot gives us one block for each pair of them. We add them together
func save_sound():
	var pairs = AudioServer.get_speaker_mode() + 1
	var bytes = PackedByteArray()
	while _microphone.can_get_buffer(SOUND_BLOCK * pairs):
		var sound = _microphone.get_buffer(SOUND_BLOCK * pairs)
		var first_byte = bytes.size()
		bytes.resize(first_byte + SOUND_BLOCK * BYTES_PER_SAMPLE)
		for i in SOUND_BLOCK:
			var sample = Vector2.ZERO
			for pair in pairs:
				sample += sound[i + pair * SOUND_BLOCK]
			sample = sample.clampf(-1, 1) * 32767 # The biggest number that fits in 16 bits
			bytes.encode_s16(first_byte + i * BYTES_PER_SAMPLE, int(sample.x))
			bytes.encode_s16(first_byte + i * BYTES_PER_SAMPLE + 2, int(sample.y))
	if not bytes.is_empty():
		write_chunk("01wb", bytes)
		_sample_count += bytes.size() / BYTES_PER_SAMPLE

# ---- The AVI file ----

# Texts are written as they are, and each number takes up 4 bytes
func write(values : Array):
	for value in values:
		if value is String:
			_file.store_buffer(value.to_ascii_buffer())
		else:
			_file.store_32(value)

# 00dc is a picture, and 01wb is sound
func write_chunk(chunk_name : String, bytes : PackedByteArray):
	_chunks.append([chunk_name, _file.get_position(), bytes.size()])
	write([chunk_name, bytes.size()])
	_file.store_buffer(bytes)
	if bytes.size() % 2 == 1:
		_file.store_8(0) # The next chunk has to start at an even number

func write_chunk_list():
	var first = _chunks[0][1] if not _chunks.is_empty() else 0
	write(["idx1", _chunks.size() * 16])
	for chunk in _chunks:
		write([chunk[0], 16, chunk[1] - first + 4, chunk[2]])

# Tells the video player how big and how long the video is, and how it is saved. The order of everything is decided by
# the AVI format. Two small numbers that share 4 bytes are written as first + second * 65536
func write_header():
	var rate = int(AudioServer.get_mix_rate())
	var file_size = _file.get_length()
	var chunks_size = 4
	for chunk in _chunks:
		chunks_size += 8 + chunk[2] + chunk[2] % 2

	_file.seek(0)
	write(["RIFF", max(file_size - 8, 0), "AVI "])
	write(["LIST", 292, "hdrl"])
	write(["avih", 56, 1000000 / FRAMES_PER_SECOND, 0, 0, 16, _frame_count, 0, 2, 0, _size.x, _size.y, 0, 0, 0, 0])
	# The pictures
	write(["LIST", 116, "strl"])
	write(["strh", 56, "vids", "MJPG", 0, 0, 0, 1, FRAMES_PER_SECOND, 0, _frame_count, 0, 0, 0, 0, _size.x + _size.y * 65536])
	write(["strf", 40, 40, _size.x, _size.y, 1 + 24 * 65536, "MJPG", _size.x * _size.y * 3, 0, 0, 0, 0])
	# The sound
	write(["LIST", 92, "strl"])
	write(["strh", 56, "auds", 0, 0, 0, 0, BYTES_PER_SAMPLE, rate * BYTES_PER_SAMPLE, 0, _sample_count, 0, 0, BYTES_PER_SAMPLE, 0, 0])
	write(["strf", 16, 1 + 2 * 65536, rate, rate * BYTES_PER_SAMPLE, BYTES_PER_SAMPLE + 16 * 65536])
	write(["LIST", chunks_size, "movi"])
