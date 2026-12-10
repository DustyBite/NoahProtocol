extends InteractableStatic

@onready var switch := $mesh/switch
var switchRestPos = .05
var switchPressPos = .025
var targetPos = .05

@export var interactItem: Node3D

# audio

@export_group("Audio")
@onready var audioPlayer := $AudioStreamPlayer3D
@export var buttonPressSound: Array[AudioStream]

func _process(_delta: float) -> void:
	switch.position.z = lerp(switch.position.z, targetPos, .1)

func interact(_body):
	if not audioPlayer.playing:
		var sound = randi_range(0, buttonPressSound.size()-1)
		audioPlayer.stream = buttonPressSound[sound]
		audioPlayer.play()
	
	if interactItem.has_method("interact"):
		interactItem.interact()
	
	targetPos = switchPressPos
	await get_tree().create_timer(1.0).timeout
	targetPos = switchRestPos
