extends Camera3D

@export var speed := 10.0
@export var boost := 3.0
@export var sensitivity := 0.002

@export_group("spawns")
@export var can : PackedScene
@export var food : PackedScene
@export var crate : PackedScene
@export var card : PackedScene

@onready var spawnPos := $Marker3D

func _ready() -> void:
	make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * sensitivity
		rotation.x = clamp(rotation.x - event.relative.y * sensitivity, -PI / 2, PI / 2)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	# Forward/sideways follows where you look; up/down is always world up.
	var move := basis * Vector3(_axis(KEY_A, KEY_D), 0, _axis(KEY_W, KEY_S))
	move.y += _axis(KEY_Q, KEY_E)
	var s := speed * 1.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		s = speed * boost
	elif Input.is_physical_key_pressed(KEY_CTRL):
		s = speed / boost
	position += move.normalized() * s * delta
	
	if Input.is_physical_key_pressed(KEY_1):
		print("spawn")
		spawnObject("can", can)
	if Input.is_physical_key_pressed(KEY_2):
		spawnObject("food", food)
		
	if Input.is_physical_key_pressed(KEY_3):
		spawnObject("crate", crate)
		
	if Input.is_physical_key_pressed(KEY_4):
		spawnObject("card", card)

func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))

func spawnObject(label, scene):
	match label:
		"can":
			var obj = scene.instantiate()
			get_parent().add_child(obj)
			obj.full = false
			obj.global_position = spawnPos.global_position
		"food":
			var obj = scene.instantiate()
			get_parent().add_child(obj)
			obj.full = false
			obj.global_position = spawnPos.global_position
		"crate":
			var obj = scene.instantiate()
			get_parent().add_child(obj)
			obj.global_position = spawnPos.global_position
		"card":
			var obj = scene.instantiate()
			get_parent().add_child(obj)
			obj.global_position = spawnPos.global_position
