extends CharacterBody3D

# Player nodes
@onready var head := $head
@onready var camera := $head/firstPersonCamera
@onready var standingCollisionShape := $standingCollisionShape
@onready var crouchingCollisionShape := $crouchingCollisionShape
@onready var playerHeightRC := $crouchRC
@onready var jumpHeightRC := $jumpRC
@onready var flashlight := $head/flashlight

var masterBusIndex = AudioServer.get_bus_index("Master")

var activeTerminal = null

#misc
@export var worldRoot: Node3D
@export var devMode: bool = false
@export var toggleCrouch: bool = false
@export var isCrouch: bool = false
var inTerminal = false
var inPauseMenu = false

var camTween: Tween
var savedCamLocal: Transform3D

# Speed Variables
var currentSpeed = 5.0
const walkingSpeed = 4.0
const sprintingSpeed = 8.0
const crouchingSpeed = 2.0

# movement Vars
var crouchingDepth = -0.5
const jumpVelocity = 4.5
var lerpSpeed = 10.0

# Input Variables
var direction = Vector3.ZERO
const mouseSens = 0.25
var flashlightToggle = 0
var buildM = 0

# Seating state
var isPaused: bool = false

# Get the gravity from the project settings
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var intRay = $head/interactionRay
var interItem


# Drag vars
var draggedItem = null
var chargedThrow: bool = false
var lastDragPosition = Vector3.ZERO
var dragVelocity = Vector3.ZERO
@export var dragStrength = 10.0  # How fast objects follow
@export var baseDragOffsetFar: float = 1.5   # Distance from camera
@export var baseDragOffsetClose: float = 0.5   # Distance from camera
@export var throwMultiplier = 5.0

# UI Items
@onready var pauseUi := $playerUi/pauseUi
@onready var mainUi := $playerUi/mainUi
@onready var uiButtonLabel := $playerUi/mainUi/buttonLabel
@onready var uiTextLabel := $playerUi/mainUi/textLabel

@onready var hStatUI := $playerUi/mainUi/hungerBar
@onready var eStatUI := $playerUi/mainUi/exhaustionBar
@onready var sStatUI := $playerUi/mainUi/sanityBar

@onready var crtEffect := $screenEffects/crtEffectLayer/crtShader

# Player Stats
var hunger: float = 100.0
var hungerMod: float = 0.0

var exhaustion: float = 100.0
var exhaustionMod: float = 0.0
var maxExhaRegen: float = 50.0

var sanity: float = 100.0
var sanityMod: float = 0.0
var inGame: bool = false

var drainRate: float = 0.25

var dragOffset: float

# Audio

@onready var audioPlayer := $AudioStreamPlayer3D

@export_group("Sound")
@export var walkSounds: Array[AudioStream] = []
@export var runSounds: Array[AudioStream] = []
@export var jumpSounds: Array[AudioStream] = []

var currentSound : String = ""

# TEMP

@onready var controlsPanel := $"playerUi/mainUi/Controls Panel"
var hideTemp: bool = false

func hidePanelTemp():
	hideTemp = !hideTemp
	
	if hideTemp:
		controlsPanel.position.y = 855.0
	elif !hideTemp:
		controlsPanel.position.y = 650.0

func _ready():
	dragOffset = baseDragOffsetFar
	
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	pauseUi.player = self
	pauseUi.settingsTab.player = self
	process_mode = Node.PROCESS_MODE_ALWAYS

func _unhandled_input(event):
	if isPaused or inTerminal:
		return
	
	# Mouse look
	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(-event.relative.x * mouseSens))
		head.rotate_x(deg_to_rad(event.relative.y * mouseSens))
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))
	
	# Other gameplay inputs
	if Input.is_action_just_pressed("flashlight"):
		toggleFlashlight()

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause") and inTerminal:
		exitTerminal()
	elif Input.is_action_just_pressed("pause"):
		togglePause()
	
	if Input.is_action_just_pressed("HIDETEMP"):
		hidePanelTemp()
	
	if isPaused:
		return
	
	playSound()
	
	sanityCheck()
	
	checkRayCol()
	
	if !devMode:
		hunger = clampf(hunger - delta * drainRate,0,100)
		exhaustion = clampf(exhaustion - delta * (drainRate + hungerMod),0,100)
		if inGame:
			sanity = clampf(sanity + delta * drainRate*4, 0, 100)
		else:
			sanity = clampf(sanity - delta * (drainRate + (hungerMod / 2) + exhaustionMod), 0, 100)
	
	updateStats()

func _input(event: InputEvent) -> void:
	if isPaused:
		return
	
	if inTerminal and activeTerminal != null:
		activeTerminal.get_viewport().push_input(event)
	
	if event.is_action_pressed("leftClick"):
		if interItem != null and interItem.has_method("receiveRayInput"):
			interItem.receiveRayInput(intRay.get_collision_point(), true)
	
	if event.is_action_pressed("interact"):
		if interItem != null and interItem.has_method("interact"):
				interItem.interact(self)

func _physics_process(delta: float) -> void:
	if isPaused:
		return
	
	if inTerminal:
		return
	
	# ALWAYS update dragged items, regardless of player authority
	if draggedItem:
		updateDraggedItem(delta)
	
	if Input.is_action_just_pressed("leftClick"):
		grabObject()
	elif Input.is_action_just_released("leftClick"):
		releaseObject()

	if Input.is_action_just_pressed("rightClick"):
		chargeThrow(true)
	elif Input.is_action_just_released("rightClick"):
		chargeThrow(false)
	
	# Only do player movement if we have authority
	if is_multiplayer_authority():
		var baseMovement = ""
		# Crouching
		if toggleCrouch:
			if Input.is_action_just_pressed("crouch"):
				isCrouch = !isCrouch
		elif !toggleCrouch:
			if Input.is_action_pressed("crouch"):
				isCrouch = true
			else:
				isCrouch = false
		
		if isCrouch:
			currentSpeed = crouchingSpeed
			head.position.y = lerp(head.position.y, 1.4 + crouchingDepth, delta * lerpSpeed)
			standingCollisionShape.disabled = true
			crouchingCollisionShape.disabled = false
		elif !playerHeightRC.is_colliding():
			head.position.y = lerp(head.position.y, 1.4, delta * lerpSpeed)
			standingCollisionShape.disabled = false
			crouchingCollisionShape.disabled = true
			
			if Input.is_action_pressed("sprint"):
				currentSpeed = sprintingSpeed
				baseMovement = "run"
			else:
				currentSpeed = walkingSpeed
				baseMovement = "walk"
		
		# Gravity
		if not is_on_floor():
			velocity += get_gravity() * delta

		# Jump
		if Input.is_action_just_pressed("ui_accept") and is_on_floor() and !jumpHeightRC.is_colliding():
			velocity.y = jumpVelocity

		# Movement
		var input_dir = Input.get_vector("left", "right", "forward", "back")
		var forward = -global_transform.basis.z
		var right = -global_transform.basis.x
		var relative_direction = (right * input_dir.x + forward * input_dir.y).normalized()
		direction = lerp(direction, relative_direction, delta * lerpSpeed)
		
		var isMoving = Vector2(direction.x, direction.z).length() > 0.1

		if !is_on_floor():
			currentSound = "jump"
		elif isMoving:
			currentSound = baseMovement
		else:
			currentSound = ""
		
		if direction != Vector3.ZERO:
			velocity.x = direction.x * (currentSpeed - (hungerMod * 4))
			velocity.z = direction.z * (currentSpeed - (hungerMod * 4))
		else:
			velocity.x = move_toward(velocity.x, 0, (currentSpeed - (hungerMod * 4)))
			velocity.z = move_toward(velocity.z, 0, (currentSpeed - (hungerMod * 4)))
		
		move_and_slide()
		
		
		for i in get_slide_collision_count():
			var collision = get_slide_collision(i)
			var collider = collision.get_collider()

			if collider is RigidBody3D:
				var collision_point = collision.get_position()
				var push_force = 10.0
			
				var push_direction = -collision.get_normal()
				collider.apply_force(push_direction * push_force * currentSpeed, collision_point - collider.global_position)

func playSound():
	match currentSound:
		"walk":
			#print("Walking")
			
			if not audioPlayer.playing:
				var sound = randi_range(0, walkSounds.size()-1)
				audioPlayer.stream = walkSounds[sound]
				audioPlayer.play()
		"run":
			#print("Running")
			
			if not audioPlayer.playing:
				var sound = randi_range(0, runSounds.size()-1)
				audioPlayer.stream = runSounds[sound]
				audioPlayer.play()
		"jump":
			pass
			#print("jumping")

func sanityCheck():
	var sanityNorm = clampf(sanity / 100.0, 0.0, 1.0)
	var insanity = 1.0 - sanityNorm

	var crtEffectMat = crtEffect.material
	crtEffectMat.set_shader_parameter("curvature", clampf(sanity / 10.0, 3, 10))
	crtEffectMat.set_shader_parameter("vignette_strength", insanity * 0.5)
	crtEffectMat.set_shader_parameter("vignette_power", insanity * 5.0)

func tweenCamTo(target, duration, onDone: Callable = Callable()):
	if camTween:
		camTween.kill()
	
	var start = camera.global_transform
	camTween = create_tween()
	camTween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camTween.tween_method(
		func(w): camera.global_transform = start.interpolate_with(target, w),
		0.0, 1.0, duration)
	
	if onDone.is_valid():
		camTween.tween_callback(onDone)

func enterTerminal(terminal, terminalCam, isGame):
	#print("enter Terminal")
	activeTerminal = terminal
	intRay.enabled = false
	savedCamLocal = camera.transform
	tweenCamTo(terminalCam.global_transform.orthonormalized(), 0.5)
	await get_tree().create_timer(0.5).timeout
	
	terminalCam.make_current()
	inTerminal = true
	if isGame:
		inGame = true

func exitTerminal():
	#print("exit Terminal")
	camera.make_current()
	var back = head.global_transform * savedCamLocal
	tweenCamTo(back, 0.4, func(): camera.transform = savedCamLocal)
	activeTerminal = null
	intRay.enabled = true
	inTerminal = false
	inGame = false

func updateStats():
	hStatUI.value = hunger
	eStatUI.value = exhaustion
	sStatUI.value = sanity
	
	if hunger < 50:
		hungerMod = .5
	else:
		hungerMod = 0.0
	
	if exhaustion < 50:
		exhaustionMod = .5
	else:
		exhaustionMod = 0.0

func consume(type, amount):
	match type:
		"eDrink":
			if exhaustion + maxExhaRegen > 100:
				exhaustion = 100
			else:
				exhaustion = exhaustion + maxExhaRegen
			maxExhaRegen = maxExhaRegen/amount
		"packFood":
			if hunger + amount > 100:
				hunger = 100
			else:
				hunger += amount

func sleep(camTarget):
	inTerminal = true
	savedCamLocal = camera.transform
	tweenCamTo(camTarget.global_transform.orthonormalized(), 0.5)
	await get_tree().create_timer(1.0).timeout
	
	exhaustion = 100
	maxExhaRegen = 50.0
	worldRoot.maxFreeFood = 2
	worldRoot.maxFreeDrink = 2
	
	var back = head.global_transform * savedCamLocal
	tweenCamTo(back, 0.4, func(): camera.transform = savedCamLocal)
	inTerminal = false

func chargeThrow(value):
	chargedThrow = value
	if value:
		dragOffset = baseDragOffsetClose
	else:
		dragOffset = baseDragOffsetFar

func grabObject():
	if intRay.is_colliding():
		var body = intRay.get_collider()
		if "canDrag" in body and body.canDrag:
			draggedItem = body
			lastDragPosition = draggedItem.global_position
			if "grabDistanceFar" and "grabDistanceClose" in body:
				baseDragOffsetFar = body.grabDistanceFar
				baseDragOffsetClose = body.grabDistanceClose
			
			dragOffset = baseDragOffsetFar
			
			if draggedItem is RigidBody3D:
				draggedItem.lock_rotation = false
				draggedItem.freeze = true
				intRay.add_exception(draggedItem)
				draggedItem.onGrab()

func releaseObject():
	baseDragOffsetFar = 1.5
	baseDragOffsetClose = 1.5
	
	dragOffset = baseDragOffsetFar
	if draggedItem:
		# Apply throw velocity
		if draggedItem is RigidBody3D:
			draggedItem.freeze = false
			var relVelo = dragVelocity
			if chargedThrow and "chargeThrow" in draggedItem and draggedItem.chargeThrow:
				var throwDirection = -camera.global_transform.basis.z
				relVelo = throwDirection * throwMultiplier
			
			draggedItem.release(relVelo)
			draggedItem.onRelease()
			intRay.remove_exception(draggedItem)
		
		draggedItem = null
		dragVelocity = Vector3.ZERO

func updateDraggedItem(delta):
	#print(camera, " | ", dragOffset)
	var targetPosition = getDragTargetPosition()
	draggedItem.moveTo(targetPosition, delta, camera.global_position)
	if chargedThrow:
		draggedItem.resetRotation(true)
	else:
		draggedItem.resetRotation(false)

func getDragTargetPosition() -> Vector3:
	if camera == null:
		return global_position
	if intRay.is_colliding():
		return intRay.get_collision_point()
	else:
		return camera.global_position + (-camera.global_transform.basis.z * dragOffset)

func getInteractable(collider: Node) -> Node:
	var node = collider
	while node != null:
		if node.is_in_group("interactable"):
			return node
		node = node.get_parent()
	return null

func checkRayCol():
	var newItem
	if intRay.is_colliding():
		newItem = getInteractable(intRay.get_collider())
		
		if newItem == null:
			return
		
		if newItem != interItem:
			# Turn off the OLD item before switching
			if interItem != null and interItem.has_method("hover"):
				interItem.hover(false)
			interItem = newItem
		
		
		if "interactText" in newItem:
			uiTextLabel.text = newItem.interactText
		
		if "interactButton" in newItem:
			uiButtonLabel.text = newItem.interactButton
		
		if interItem.has_method("hover"):
			interItem.hover(true)
	else:
		if interItem != null:
			if interItem.has_method("hover"):
				interItem.hover(false)
		interItem = null
		uiTextLabel.text = ""
		uiButtonLabel.text = ""

func toggleFlashlight():
	if flashlightToggle == 0:
		flashlight.light_energy = 1
		flashlightToggle = 1
	else:
		flashlight.light_energy = 0
		flashlightToggle = 0

func togglePause():
	if isPaused:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		isPaused = false
		pauseUi.visible = false
		mainUi.visible = true
		if worldRoot != null:
			if Globals.singleplayerMode:
				get_tree().paused = false
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		isPaused = true
		pauseUi.visible = true
		mainUi.visible = false
		if worldRoot != null:
			if Globals.singleplayerMode:
				get_tree().paused = true
