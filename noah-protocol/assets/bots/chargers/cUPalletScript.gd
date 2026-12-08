extends chargerUnitBase

# Export Vars

@export_category("area3Ds")
@export var storageRoomArea: Area3D
@export var transitionRoomArea: Area3D
@export var containerArea: Area3D
@export_category("storagePosMarkers")
@export var unpackStation: Node
@export var storagePosA: Node
@export var storagePosB: Node

# Base vars
var checkTimer: float = 1.0
var unprocessedPalletArray: Array
var storedPalletArray: Array
var botIdle: bool = true
var storageA: Array
var storageB: Array

@export var containerPosMarkers: Node   # marker group inside the container, same type as storagePosA/B

var containerSlots: Array

func _ready() -> void:
	
	if storagePosA != null:
		for slot in storagePosA.get_children():
			storageA.append(slot)
	
	if storagePosB != null:
		for slot in storagePosB.get_children():
			storageB.append(slot)
	
	if containerPosMarkers != null:
		containerSlots = containerPosMarkers.markerArray

func _process(delta: float) -> void:
	super._process(delta)
	
	if !activeStation:
		return
	
	if checkTimer <= 0:
		checkTimer = 1.0
		if assignedBot.currentTask == "idle":
			getTask()
	else:
		checkTimer -= delta

func checkArea(area3D, array, location):
	for body in area3D.get_overlapping_bodies():
		if body is RigidBody3D:
			if body.type == "pallet":
				if !body.checkPallet():
					if location == null:
						if !array.has(body):
							array.append(body)
					elif body.location == location:
						if !array.has(body):
							array.append(body)

func getTask():
	if unprocessedPalletArray.is_empty():
		checkArea(containerArea, unprocessedPalletArray, null)
		checkArea(storageRoomArea, unprocessedPalletArray, null)
	
	#moveProcessedPallets()
	if returnProcessedPallet():
		return
	moveUnprocessedPallets()
	transferUnprocessedPallets()


func transferUnprocessedPallets():
	var unpackSlot = unpackStation.palletPosMarker
	
	if unpackSlot.occupied:
		return
	elif storedPalletArray.is_empty():
		var closestPallet = null
		for pallet in unprocessedPalletArray:
			if closestPallet == null or global_position.distance_to(closestPallet.global_position) > global_position.distance_to(pallet.global_position):
				closestPallet = pallet
		
		if closestPallet == null:
			return
		
		freeSlotUnder(closestPallet)
		
		assignedBot.assignTask(closestPallet, unpackSlot, "grabObject")

func moveUnprocessedPallets():
	if storedPalletArray.is_empty():
		checkArea(containerArea, storedPalletArray, "container")
	if !storedPalletArray.is_empty():
		var closestPallet = null
		for pallet in storedPalletArray:
			if closestPallet == null or global_position.distance_to(closestPallet.global_position) > global_position.distance_to(pallet.global_position):
				closestPallet = pallet
		
		var emptySlot = null
		var upSlot = unpackStation.palletPosMarker
		if upSlot.occupied == false:
			emptySlot = upSlot
			closestPallet.location = "unpacking"
			upSlot.occupied = true
		
		if emptySlot == null:
			for slot in storageA:
				if slot.occupied == false:
					emptySlot = slot
					closestPallet.location = "storage"
					slot.occupied = true
					break
		
		if emptySlot == null:
			for slot in storageB:
				if slot.occupied == false:
					emptySlot = slot
					closestPallet.location = "storage"
					slot.occupied = true
					break
		
		assignedBot.assignTask(closestPallet, emptySlot, "grabObject")
		storedPalletArray.erase(closestPallet)

func returnProcessedPallet() -> bool:
	var pallet = findProcessedPallet()
	if pallet == null:
		return false

	var dest = firstFreeSlot(containerSlots)
	if dest == null:
		return false   # container is full, try again next tick

	dest.occupied = true
	unpackStation.palletPosMarker.occupied = false
	pallet.crateState = "processed"   # so the container scan never picks it up as unprocessed
	assignedBot.assignTask(pallet, dest, "grabObject")
	unprocessedPalletArray.erase(pallet)
	return true


func findProcessedPallet():
	for pallet in unprocessedPalletArray:
		if pallet.checkPallet():
			return pallet


func isFullyProcessed(pallet) -> bool:
	# an empty pallet would pass checkPallet() trivially, so require at least one crate
	var hasCrate := false
	for slot in pallet.crateSlots:
		if slot.slottedItem != null:
			hasCrate = true
			break
	return hasCrate and pallet.checkPallet()


func firstFreeSlot(slots: Array):
	for slot in slots:
		if slot.occupied == false:
			return slot
	return null


func freeSlotUnder(pallet) -> void:
	var all: Array = storageA + storageB
	#all.append(unpackStation.palletPosMarker)
	for slot in all:
		if slot.global_position.distance_to(pallet.global_position) < 1.0:
			slot.occupied = false
