extends Node3D
class_name chargerUnitBase

# Export Vars

@export var assignedBot: Node

# Onready Vars

@onready var chargerPos := $chargerPosition
@onready var rack := $rack

# Basic Vars

var activeStation: bool = false
var rackMultipler: float = 0.0

func _process(_delta: float) -> void:
	checkRack()

func checkRack():
	if rack.slottedItem != null:
		activeStation = true
		assignedBot.activeBot = true
		
		match rack.slottedItem.tier:
			"tier1":
				rackMultipler = 1.0
			"tier2":
				rackMultipler = 2.0
			"tier3":
				rackMultipler = 3.0
		
	else:
		activeStation = false
		assignedBot.activeBot = false
		rackMultipler = 0.0
	
	assignedBot.updateSpeed(rackMultipler)

func interact():
	resetBot()

func resetBot():
	if assignedBot != null:
		var currentActive = assignedBot.activeBot
		assignedBot.activeBot = false
		await get_tree().create_timer(0.1).timeout
		assignedBot.global_transform = chargerPos.global_transform
		
		assignedBot.activeBot = currentActive
