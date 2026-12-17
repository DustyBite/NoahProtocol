extends Control

class_name AsteroidsBoard

@onready var ship: AsteroidShip = $Ship
@onready var large_asteroids: Node2D = $LargeAsteroids
@onready var small_asteroids: Node2D = $SmallAsteroids
@onready var bullets: Node2D = $Bullets
@onready var large_asteroid_scene = preload("res://assets/TEMP/ArcadeMachines/Games/Asteroids/Scenes/large_asteroid.tscn")
@onready var small_asteroid_scene = preload("res://assets/TEMP/ArcadeMachines/Games/Asteroids/Scenes/small_asteroid.tscn")
@onready var bullet_scene = preload("res://assets/TEMP/ArcadeMachines/Games/Asteroids/Scenes/bullet.tscn")
@onready var life_sprite_scene = preload("res://assets/TEMP/ArcadeMachines/Games/Asteroids/Scenes/life_sprite.tscn")
@onready var current_score_label: Label = $HUD/CurrentScore
@onready var best_score_label: Label = $HUD/BestScore
@onready var life_display: Node2D = $HUD/LifeTracker
@onready var game_over_screen: Control = $GameOverScreen

var current_score : int
var current_lives : int
var game_active : bool
var game_over : bool
var dead : bool
var time_since_asteroid_spawn : float
var asteroid_spawn_cooldown : float
var score_since_oneup : int
var max_large_asteroids : int
var max_total_asteroids : int

@export var starting_lives := 3
@export var oneup_score := 5000
@export var max_pos := Vector2(768, 568)
@export var min_pos := Vector2(32, 32)
@export var width := 736
@export var height := 536
@export var spawn_radius := 400
@export var target_radius := 150.0
@export var asteroid_speed_range := Vector2(0.5, 1.5)
@export var missile_base_speed := 10.0
@export var max_missiles := 5
@export var missile_lifespan := 2.5
@export var asteroid_score := 50
@export var starting_max_large_asteroids := 5
@export var starting_max_total_asteroids := 10
@export var asteroid_spawn_cooldown_range := Vector2(0.5, 2.5)

func _ready():
	load_game()

func load_game():
	game_active = false
	dead = false
	game_over = false
	current_lives = starting_lives
	update_lives()
	current_score = 0
	score_since_oneup = 0
	update_best()
	update_score(0)
	game_over_screen.hide()
	max_large_asteroids = starting_max_large_asteroids
	max_total_asteroids = starting_max_total_asteroids

func play_again():
	for child in large_asteroids.get_children() + small_asteroids.get_children() + bullets.get_children():
		child.queue_free()
	ship.spawn()
	load_game()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not game_active and not dead and not game_over:
		start_game()
	if event.is_action_pressed("interact") and game_over:
		play_again()

func _process(delta: float) -> void:
	if not game_active:
		return
	time_since_asteroid_spawn += delta
	if time_since_asteroid_spawn >= asteroid_spawn_cooldown and asteroid_spawn_check():
		spawn_large_asteroid()

func asteroid_spawn_check():
	var valid = true
	if large_asteroids.get_child_count() >= max_large_asteroids:
		valid = false
	if large_asteroids.get_child_count() + small_asteroids.get_child_count() >= max_total_asteroids:
		valid = false
	return valid

func start_game():
	ship.start()
	game_active = true
	spawn_large_asteroid()

func spawn_large_asteroid():
	var new_asteroid = large_asteroid_scene.instantiate()
	large_asteroids.add_child(new_asteroid)
	new_asteroid.board = self
	var spawnpoint = Vector2(0, 1 * spawn_radius).rotated(deg_to_rad(randf_range(0.0, 360.0)))
	spawnpoint += Vector2(400, 300)
	new_asteroid.position = spawnpoint
	var target = Vector2(0, -1 * randf_range(0.0, target_radius)).rotated(deg_to_rad(randf_range(0.0, 360.0)))
	target += Vector2(400, 300)
	var angle = spawnpoint.angle_to_point(target) + deg_to_rad(90)
	new_asteroid.rotation = angle
	new_asteroid.direction = angle
	new_asteroid.speed = randf_range(asteroid_speed_range[0], asteroid_speed_range[1])
	new_asteroid.score = asteroid_score / 2
	time_since_asteroid_spawn = 0.0
	asteroid_spawn_cooldown = randf_range(asteroid_spawn_cooldown_range[0], asteroid_spawn_cooldown_range[1])

func spawn_small_asteroids(pos: Vector2):
	for i in range(4):
		var new_asteroid = small_asteroid_scene.instantiate()
		small_asteroids.add_child.call_deferred(new_asteroid)
		new_asteroid.board = self
		new_asteroid.position = pos
		var angle = randf_range(0.0, 360.0)
		new_asteroid.rotation = angle
		new_asteroid.direction = angle
		new_asteroid.speed = randf_range(asteroid_speed_range[0], asteroid_speed_range[1])
		new_asteroid.score = asteroid_score

func spawn_missile():
	if bullets.get_child_count() >= max_missiles:
		return
	var missile = bullet_scene.instantiate()
	bullets.add_child(missile)
	missile.board = self
	missile.position = ship.position + Vector2(0, -12).rotated(ship.direction)
	missile.rotation = ship.direction
	missile.direction = ship.direction
	missile.speed = missile_base_speed
	missile.lifespan = missile_lifespan

func respawn_player():
	dead = true
	current_lives -= 1
	update_lives()
	if current_lives <= 0:
		gameover()
		return
	await get_tree().create_timer(0.5).timeout
	for asteroid in large_asteroids.get_children() + small_asteroids.get_children():
		if Vector2(400, 300).distance_to(asteroid.position) <= 64:
			asteroid.despawn()
	for bullet in bullets.get_children():
		bullet.despawn()
	ship.spawn()
	dead = false

func gameover():
	game_over = true
	game_over_screen.show()
	if current_score > BestScores.asteroids_highscore:
		BestScores.asteroids_highscore = current_score
	update_best()

func update_lives():
	var last_lives_update = life_display.get_child_count()
	if last_lives_update == current_lives:
		return
	elif current_lives > last_lives_update:
		while current_lives > last_lives_update:
			var new_life = life_sprite_scene.instantiate()
			life_display.add_child(new_life)
			new_life.position = Vector2.ZERO
			new_life.position.x += 32 * last_lives_update
			last_lives_update += 1
	else:
		while current_lives < last_lives_update:
			var last_index = last_lives_update - 1
			var last_child = life_display.get_child(last_index)
			last_child.queue_free()
			last_lives_update -= 1

func update_score(score: int):
	current_score += score
	current_score_label.text = "Score: " + str(current_score)
	score_since_oneup += score
	if score_since_oneup >= oneup_score:
		current_lives += 1
		update_lives()
		score_since_oneup -= oneup_score
		max_large_asteroids += 1
		max_total_asteroids += 2

func update_best():
	best_score_label.text = "Best: " + str(BestScores.asteroids_highscore)
