extends chargerUnitBase

# Export vars
@export var processStations: Array[Node]   # each has .crateProcessor.crateSlots
@export var unloadStation: Node   # the station that has .unprocessedSlots and .processedSlots
@export var lonelyCrateWait: float = 10.0  # seconds to wait for a second crate before taking a lone one

@export_category("area3Ds")
@export var roomArea: Area3D               # only used to find stray crates

# Base vars
var checkTimer: float = 1.0
var busy := false                  # true while a step list is running
var jobKind := ""                  # "deliver" or "collect"
var currentStation = null
var claimedCrates: Array = []      # crates the bot is already working on
var reservedSlots: Array = []      # slots something is already headed for
var stationJobs: Dictionary = {}   # station -> crates it is processing
var steps: Array = []              # queue of {task, obj, loc}
var loneSince := -1.0


func _ready() -> void:
	assignedBot.taskFinished.connect(nextStep)


func _process(delta: float) -> void:
	super._process(delta)
	
	if !activeStation:
		return
	
	if checkTimer > 0:
		checkTimer -= delta
		return
	checkTimer = 1.0

	if not busy and assignedBot.currentTask == "idle":
		tick()


# --- Main loop: runs once a second, only when the bot is free ---

func tick() -> void:
	# 1. collect from a finished station first, since that frees it up
	for station in processStations:
		if station.processedCrate and startCollect(station):
			return

	# 3. otherwise deliver crates to a free station
	startDeliver()


# --- Delivering: unloading station -> a free processing station ---

func startDeliver() -> void:
	var perJob = assignedBot.carrySlots.size()

	var crates: Array = []
	for slot in unloadStation.unprocessedSlots.get_children():
		var crate = slot.slottedItem
		if crate != null and !claimedCrates.has(crate):
			crates.append(crate)
			if crates.size() == perJob:
				break

	if crates.is_empty():
		loneSince = -1.0
		return
	if not pairReady(crates.size(), perJob):
		return

	var station = findFreeStation(crates.size())
	if station == null:
		return   # every station is busy, try again next tick

	var targets = freeSlots(slotsOf(station), crates.size())

	stationJobs[station] = crates.duplicate()
	claimedCrates.append_array(crates)
	reservedSlots.append_array(targets)
	loneSince = -1.0

	buildSteps(crates, targets, unloadStation.pickupSpot, null)
	steps.append({"task": "setStation", "station": station, "full": true})
	currentStation = station
	runSteps("deliver")



# True when there's a full load, or when a lone crate has waited long enough
func pairReady(count: int, perJob: int) -> bool:
	if count >= perJob:
		loneSince = -1.0
		return true
	var now = Time.get_ticks_msec() / 1000.0
	if loneSince < 0.0:
		loneSince = now
	return now - loneSince >= lonelyCrateWait


func findFreeStation(count: int):
	for station in processStations:
		if stationJobs.has(station) or station.crateSlotsFull or station.processedCrate:
			continue
		var slots = slotsOf(station)
		if slots.all(func(s): return s.slottedItem == null) and freeSlots(slots, count).size() == count:
			return station
	return null


func slotsOf(station) -> Array:
	return station.crateProcessor.crateSlots


# --- Collecting: finished station -> unloading station ---

var collectCrates: Array = []   # crates in the current collect trip

func startCollect(station) -> bool:
	var done = findProcessedCrate(station)
	if done == null:
		station.processedCrate = false   # stale flag, nothing is actually finished
		return false

	var targets = freeSlots(unloadStation.processedSlots.get_children(), 1)
	if targets.is_empty():
		return false   # no room at the unloading station, try again next tick

	# is another crate in this station also finished?
	var othersDone := false
	for slot in slotsOf(station):
		var c = slot.slottedItem
		if c != null and c != done and crateIsProcessed(c):
			othersDone = true

	collectCrates = [done]
	reservedSlots.append_array(targets)
	buildSteps([done], targets, null, unloadStation.pickupSpot)

	# right after the grab: a slot is free again, and only clear "processed" if nothing else is done
	var flags = {"task": "setStation", "station": station, "full": false}
	if not othersDone:
		flags["processed"] = false
	steps.insert(1, flags)

	currentStation = station
	runSteps("collect")
	return true

func findProcessedCrate(station):
	for slot in slotsOf(station):
		var c = slot.slottedItem
		if c != null and crateIsProcessed(c):
			return c
	return null


func crateIsProcessed(crate) -> bool:
	var sawCard := false
	for slot in crate.cassettesSlots:
		var card = slot.slottedItem
		if card != null:
			sawCard = true
			if card.status == "loaded" or card.status == "processing":
				return false
	if sawCard:
		return true

	# lid closed, so the cards are unloaded: use the crate's saved card data
	for d in crate.cardData:
		if d.card == 1 and (d.status == "loaded" or d.status == "processing"):
			return false
	return true

# --- Step queue ---

func buildSteps(crates: Array, targets: Array, grabStand = null, dropStand = null) -> void:
	steps.clear()
	for c in crates:
		steps.append({"task": "grab", "obj": c, "stand": grabStand})
	for i in crates.size():
		steps.append({"task": "drop", "obj": crates[i], "loc": targets[i], "stand": dropStand})


func runSteps(kind: String) -> void:
	jobKind = kind
	busy = true
	nextStep()


func nextStep() -> void:
	if not busy:
		return   # not our job, ignore finished-task signals

	if steps.is_empty():
		stepsFinished()
		return

	var s = steps.pop_front()

	# no bot task needed: just set the station's flags and move on
	if s.task == "setStation":
		if is_instance_valid(s.station):
			if s.has("full"):
				s.station.crateSlotsFull = s.full
			if s.has("processed"):
				s.station.processedCrate = s.processed
		nextStep()
		return

	if (s.task == "grab" or s.task == "drop") and not is_instance_valid(s.obj):
		nextStep()   # crate vanished, skip it
		return
	assignedBot.startTask(s.task, s.get("obj"), s.get("loc"), s.get("stand"))


func stepsFinished() -> void:
	reservedSlots.clear()

	if jobKind == "collect":
		for c in collectCrates:
			claimedCrates.erase(c)
		collectCrates.clear()
		# only forget the station once it's actually empty
		if slotsOf(currentStation).all(func(s): return s.slottedItem == null):
			stationJobs.erase(currentStation)

	currentStation = null
	jobKind = ""
	busy = false


# --- Helpers ---

func freeSlots(slots: Array, count: int) -> Array:
	var result: Array = []
	for slot in slots:
		if slot.slottedItem == null and !reservedSlots.has(slot):
			result.append(slot)
			if result.size() == count:
				break
	return result


func allProcessed(crates: Array) -> bool:
	for crate in crates:
		if not is_instance_valid(crate):
			continue
		for slot in crate.cassettesSlots:
			var card = slot.slottedItem
			if card != null and (card.status == "loaded" or card.status == "processing"):
				return false
	return true


func findStrayCrate():
	var closest = null
	for body in roomArea.get_overlapping_bodies():
		if "type" in body and body.type == "crate" and body.slot == null and !claimedCrates.has(body):
			if closest == null or global_position.distance_to(body.global_position) < global_position.distance_to(closest.global_position):
				closest = body
	return closest
