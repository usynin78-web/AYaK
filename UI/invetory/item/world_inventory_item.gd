extends Area2D
class_name WorldInventoryItem

# Ресурс предмета, который лежит в мире. Назначается при создании или восстановлении.
@export var item_data: ItemData
# Оригинальный путь .tres, сохраняемый даже для повернутой копии ItemData.
@export var item_resource_path: String = ""
# True для предмета, выброшенного из инвентаря: он не должен считаться удалённым сюжетным объектом.
@export var is_dropped_inventory_item: bool = true

var player: Node2D
var player_inside := false
var prompt_layer: CanvasLayer
var pickup_prompt: Control


func _ready() -> void:
	add_to_group("world_inventory_item")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_create_pickup_prompt()
	_update_icon()


func _process(_delta: float) -> void:
	if not player_inside or not is_instance_valid(player):
		return
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * (player.global_position + Vector2(0, -130))
	pickup_prompt.position = screen_pos + Vector2(-90, 30)
	pickup_prompt.visible = true
	if Input.is_action_just_pressed("pickup_item"):
		_pick_up()


# Отображает иконку ItemData как мировой спрайт.
func _update_icon() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null and item_data != null:
		sprite.texture = item_data.icon


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player = body
		player_inside = true
		pickup_prompt.visible = true


func _on_body_exited(body: Node2D) -> void:
	if body == player:
		player = null
		player_inside = false
		pickup_prompt.visible = false


# Подбирает предмет только после подтверждения инвентаря. При нехватке места он остаётся в мире.
func _pick_up() -> void:
	var inventory := get_tree().get_first_node_in_group("inventory")
	if inventory == null or item_data == null or not inventory.has_method("add_item"):
		return
	if not inventory.add_item(item_data):
		return
	CheckpointManager.unregister_dropped_item(item_resource_path if not item_resource_path.is_empty() else item_data.resource_path, global_position)
	queue_free()


func _create_pickup_prompt() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.name = "PickupPromptLayer"
	add_child(prompt_layer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = preload("res://Gameplay object button/Qbutton.svg")
	icon.custom_minimum_size = Vector2(60, 60)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var label := Label.new()
	label.text = "Взять"
	label.add_theme_font_override("font", preload("res://font/Neucha forayak/Neucha-Regular.ttf"))
	label.add_theme_font_size_override("font_size", 42)
	row.add_child(label)
	prompt_layer.add_child(row)
	pickup_prompt = row
	pickup_prompt.hide()
