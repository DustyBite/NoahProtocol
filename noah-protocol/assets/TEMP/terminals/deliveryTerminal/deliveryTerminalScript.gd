extends Node

# Export vars

@export var container : Node
@export var containerArea : Area3D

# Onready vars

@onready var counterLabelA := $SubViewport/Control/Panel/counterA
@onready var counterLabelB := $SubViewport/Control/Panel/counterB
@onready var textLabel := $SubViewport/Control/Panel/textLabel

# Basic vars

var checkTimer: float = 2.5

var palletArray : Array

func _process(delta: float) -> void:
	if checkTimer <= 0:
		checkTimer = 2.5
		#print("Tick")
		if containerArea != null:
			checkContainer()
	else:
		checkTimer -= delta

func checkContainer():
	var newArray : Array
	for body in containerArea.get_overlapping_bodies():
		if body.is_in_group("pallet"):
			newArray.append(body)
	
	if palletArray != newArray:
		palletArray = newArray
	
	var totalPallet : int = palletArray.size()
	updateCounter(counterLabelA, totalPallet, 10)
	
	var procPallet: int = 0
	for pallet in palletArray:
		if pallet.checkPallet():
			procPallet += 1
	
	updateCounter(counterLabelB, procPallet, 10)

func updateCounter(label, valueA, valueB):
	var finalText = str(valueA) + "/" + str(valueB)
	label.text = finalText

func interact():
	for pallet in palletArray:
		if !pallet.checkPallet():
			textLabel.text = "Not all Pallets Processed"
			
			break
		
		textLabel.text = "Swapping Container"
		await container.swapContainer()
		textLabel.text = "Container Swapped"
		await get_tree().create_timer(1.0).timeout
		textLabel.text = ""
