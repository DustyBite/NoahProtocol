extends InteractableDynamic
class_name crateObj

# EXPORT VAR

@export var spawnCassettes : bool = true

# ONREADY VAR

@onready var cassettes := preload("res://assets/interactables/cassetteItems/cassette/cartridge.tscn")
@onready var crateColBox:= $CollisionShape3D
@onready var lidRotate := $lidRotate

# BASIC VAR

var lidOpenRot: float = -1.5
var lidCloseRot: float  = 0.0
var lidTargetRot: float  = 0.0

var lidOpen: bool = false
var cratecolClosed := .4
var cratecolOpen := .3

var cassettesSlots: Array
var cardData: Array = []

var interacting: bool = false
var currentInteractText: String
var openText: String = "OPEN CRATE"
var closeText: String = "CLOSE CRATE"
var interactButtonText: String = "[ E ]"

var grounded: bool = false
var gRange: float = 0.05

var lastVelocity: Vector3
var collisionThreshold: float = 1.5
var colCheckCooldown: bool = false

# Audio
@onready var audioPlayer := $audioPlayer

@export_group("Sound")
@export var openSound: Array[AudioStream] = []
@export var dropSound: AudioStream

func _ready() -> void:
	super._ready()

	getSlots()
	
	if lidOpen:
		currentInteractText = closeText
	else:
		currentInteractText = openText
	
	crateColBox.shape = crateColBox.shape.duplicate(true)
	
	#loadCassettes()
	#spawnCassettes = false
	#closeLid()

func _process(_delta: float) -> void:
	lidRotate.rotation.z = lerp(lidRotate.rotation.z, lidTargetRot, .1)
	
	changeText()
	
	if rotation.x > gRange or rotation.x < -gRange or rotation.z > gRange or rotation.z < -gRange :
		grounded = false
	else:
		grounded = true

func _physics_process(_delta: float) -> void:
	
	if !dragged:
		checkCollision()

func checkCollision():
	var velocityDifference = (lastVelocity - linear_velocity).length()
	if velocityDifference > collisionThreshold and !colCheckCooldown:
		colCheckCooldown = true
		audioPlayer.stream = dropSound
		audioPlayer.play(1.0)
		await get_tree().create_timer(1.0).timeout
		audioPlayer.stop()
		
		colCheckCooldown = false
	
	lastVelocity = linear_velocity

func getSlots():
	for cardSlot in $slotMarkers.get_children():
		cassettesSlots.append(cardSlot)
	return

func loadCassettes():
	for i in range(cassettesSlots.size()):
		var cardSlot = cassettesSlots[i]
		if cardSlot.slottedItem != null:
			continue  # already occupied, don't double-spawn
		
		if cardData.is_empty():
			print("AAAA")
			for j in cassettesSlots.size():
				cardData.append({"card": 1, "status": null, "caseColor": Color(), "handleColor": Color()})
			
		var data = cardData[i]
		
		if cardSlot.has_method("loadCard"):
			cardSlot.loadCard(cassettes, data.card == 1, data.status, data.caseColor, data.handleColor)
	return

func deloadCassettes():
	for i in range(cassettesSlots.size()):
		var cardSlot = cassettesSlots[i]
		var card = cardSlot.slottedItem
		if card != null:
			cardData[i] = {"card": 1, "status": card.status, "caseColor": card.caseColor, "handleColor": card.handleColor}
		else: 
			cardData[i] = {"card": 0, "status": null, "caseColor": Color(), "handleColor": Color()}
		if cardSlot.has_method("deloadItem"):
			cardSlot.deloadCard()
	return

func get_save_data() -> Array:
	for i in range(cassettesSlots.size()):
		var card = cassettesSlots[i].slottedItem
		if card != null:
			cardData[i] = {
				"card": 1,
				"status": card.status,
				"caseColorR": card.caseColor.r,
				"caseColorG": card.caseColor.g,
				"caseColorB": card.caseColor.b,
				"handleColorR": card.handleColor.r,
				"handleColorG": card.handleColor.g,
				"handleColorB": card.handleColor.b}
		# else: leave cardData[i] untouched — deloadCassettes() already recorded this slot correctly
	#print(cardData)
	return cardData.duplicate(true)

func apply_save_data(data: Array) -> void:
	for card in data:
		if card["card"] != 0:
			card["caseColor"] = Color(card["caseColorR"], card["caseColorG"], card["caseColorB"])
			card["handleColor"] = Color(card["handleColorR"], card["handleColorG"], card["handleColorB"])
		else:
			card["caseColor"] = Color()
			card["handleColor"] = Color()
		
		card.erase("caseColorR")
		card.erase("caseColorG")
		card.erase("caseColorB")
		card.erase("handleColorR")
		card.erase("handleColorG")
		card.erase("handleColorB")
		
	cardData = data.duplicate(true)
	#print(cardData)

func changeText():
	if lidOpen:
		currentInteractText = closeText
	else:
		currentInteractText = openText
	
	if !placed and grounded:
		interactText = currentInteractText
		interactButton = interactButtonText
	else:
		if slot != null:
			if !slot.interactable:
				interactText = ""
				interactButton = ""
			else:
				interactText = currentInteractText
				interactButton = interactButtonText

func getTotalPoints():
	var total = 0
	for i in range(cassettesSlots.size()):
		var cardSlot = cassettesSlots[i]
		if cardSlot.slottedItem == null:
			return
		var status = cardData[i].status
		match status:
			"loaded": total += -20
			"processing": total +=  0
			"clear": total +=  15
			"corrupted": total +=  -5
	return total

func checkCrate():
	for i in range(cassettesSlots.size()):
		var cardSlot = cassettesSlots[i]
		if cardSlot.slottedItem == null:
			return
		var status = cardData[i].status
		match status:
			"loaded": 
				return false
			"processing":
				return false
	
	return true

func interact(_body):
	if placed and !slot.interactable:
		return
	
	if interacting or !grounded:
		return
	
	if !lidOpen:
		openLid()
	else:
		closeLid()

func openLid():
	interacting = true
	loadCassettes()
	
	freeze = true
	lidOpen = true
	lidTargetRot = lidOpenRot
	
	lidSound()
	
	for cardSlot in cassettesSlots:
		cardSlot.InteractOn()
	
	crateColBox.shape.size.y = .3
	crateColBox.position.y = -.1
	
	self.canDrag = false
	
	interacting = false

func closeLid():
	interacting = true
	
	if !placed:
		freeze = false
	
	self.canDrag = true
	lidOpen = false
	lidTargetRot = lidCloseRot
	
	lidSound()
	
	for cardSlot in cassettesSlots:
		cardSlot.InteractOff()
	
	crateColBox.shape.size.y = .5
	crateColBox.position.y = 0
	
	
	await get_tree().create_timer(0.5).timeout
	deloadCassettes()
	
	interacting = false

func lidSound():
	#if not audioPlayer.playing:
	var sound = randi_range(0, openSound.size()-1)
	audioPlayer.stream = openSound[sound]
	audioPlayer.play(0.1)
	await get_tree().create_timer(0.7).timeout
	audioPlayer.stop()
