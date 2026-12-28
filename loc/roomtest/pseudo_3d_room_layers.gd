extends Node

# Псевдо-3D поверх существующего цельного фона.
# Не требует разрезать комнату на отдельные PNG: шейдер меняет UV-текстуру
# в зависимости от положения Кира, создавая эффект перспективного параллакса.

const LAYER_SHADER := preload("res://loc/roomtest/pseudo_3d_layers.gdshader")

@export var max_shift: Vector2 = Vector2(0.035, 0.028)
@export_range(0.0, 0.9, 0.01) var edge_depth: float = 0.22

var _background: Control
var _material: ShaderMaterial
var _blend: float = 0.0
var _shift := Vector2.ZERO
var _world_visuals: Dictionary = {}
var _room_root: Node2D


# Подключает шейдер к имеющемуся TextureRect и слушает настройку режима.
func setup(background: Control) -> void:
	_background = background
	_room_root = background.get_parent() as Node2D

	_material = ShaderMaterial.new()
	_material.shader = LAYER_SHADER
	_material.set_shader_parameter("edge_depth", edge_depth)
	_background.material = _material

	if not SettingsManager.pseudo_3d_changed.is_connected(_on_mode_changed):
		SettingsManager.pseudo_3d_changed.connect(_on_mode_changed)

	_on_mode_changed(SettingsManager.pseudo_3d)


# Включает эффект или сразу возвращает обычный фон.
func _on_mode_changed(enabled: bool) -> void:
	_blend = 1.0 if enabled else 0.0
	if _material != null:
		_material.set_shader_parameter("shift", _shift * _blend)
	if not enabled:
		_restore_world_visuals()


# Пересчитывает перспективу каждый кадр, без задержки и инерции.
func _process(_delta: float) -> void:
	if _background == null or _material == null:
		return

	if SettingsManager.pseudo_3d:
		_update_shift()
		_update_world_visuals()
	else:
		_restore_world_visuals()


# Сдвиг фона зависит от положения Кира относительно центра комнаты.
func _update_shift() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var offset := Vector2.ZERO

	if player != null:
		var feet_marker := player.get_node_or_null("Marker2D") as Node2D
		var player_reference := feet_marker.global_position if feet_marker != null else player.global_position
		var rect: Rect2 = _background.get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			var normalized := (player_reference - rect.position) / rect.size
			offset = ((normalized - Vector2(0.5, 0.5)) * 2.0).clamp(Vector2(-1, -1), Vector2(1, 1))

	_shift = Vector2(-offset.x * max_shift.x, -offset.y * max_shift.y)
	_material.set_shader_parameter("shift", _shift * _blend)


# Сдвигает визуальные спрайты предметов и NPC в соответствии с глубиной.
# Их физические координаты и коллизии не меняются.
func _update_world_visuals() -> void:
	if _room_root == null or _background == null:
		return

	var visuals: Array[Node2D] = []
	_collect_visual_nodes(_room_root, visuals)
	var room_rect: Rect2 = _background.get_global_rect()
	if room_rect.size.x <= 0.0 or room_rect.size.y <= 0.0:
		return

	for visual in visuals:
		if not is_instance_valid(visual):
			continue
		if not _world_visuals.has(visual):
			_world_visuals[visual] = Vector2.ZERO

		var previous_offset: Vector2 = _world_visuals[visual]
		visual.global_position -= previous_offset

		var uv := (visual.global_position - room_rect.position) / room_rect.size
		var weight := _depth_ratio(uv)
		var new_offset := _shift * room_rect.size * weight * _blend
		visual.global_position += new_offset
		_world_visuals[visual] = new_offset


# Собирает спрайты комнаты, но не добавляет им повторный сдвиг.
func _collect_visual_nodes(node: Node, result: Array[Node2D]) -> void:
	for child in node.get_children():
		if child is Sprite2D or child is AnimatedSprite2D:
			result.append(child as Node2D)
		_collect_visual_nodes(child, result)


# Оценивает глубину точки: ближе к краям комнаты сдвиг сильнее.
func _depth_ratio(uv: Vector2) -> float:
	var vanishing := Vector2(0.5, 0.42)
	var distance := (uv - vanishing).length()
	return clampf(distance / 0.65, 0.0, 1.0)


# Возвращает NPC и предметы на исходные позиции при выключении эффекта.
func _restore_world_visuals() -> void:
	for visual in _world_visuals.keys():
		if is_instance_valid(visual):
			visual.global_position -= _world_visuals[visual]
	_world_visuals.clear()
