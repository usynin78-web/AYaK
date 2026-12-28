extends Node

# Псевдо-3D комнаты из пяти слоёв (потолок, задняя стена, пол, левая и правая стены).
# В режиме 2D показывается прежний цельный фон, а слои скрыты и даже не загружаются.
# При включении псевдо-3D цельный фон прячется, слои накладываются точно на его место,
# а шейдер сдвигает их по глубине вслед за положением Кира.

const LAYER_SHADER := preload("res://loc/roomtest/pseudo_3d_layers.gdshader")
# Порядок рисования: слои не перекрываются, порядок важен только на стыках.
const LAYER_PATHS: Array[String] = [
	"res://loc/roomtest/room/ceiling.png",
	"res://loc/roomtest/room/back_wall.png",
	"res://loc/roomtest/room/floor.png",
	"res://loc/roomtest/room/left_wall.png",
	"res://loc/roomtest/room/right_wall.png"
]

# Границы задней стены в пикселях слоя (left, top, right, bottom): они задают
# точку схода и глубину. Если перерисуете слои, поправьте значения здесь.
@export var inner_rect_px: Rect2 = Rect2(699, 467, 1155, 568)
# Максимальный сдвиг задней стены в долях размера картинки (по X и по Y).
@export var max_shift: Vector2 = Vector2(0.07, 0.055)
# Насколько сильно ближние поверхности участвуют в параллаксе: меньше = глубже выражен эффект.
@export_range(0.0, 0.9, 0.01) var edge_depth: float = 0.22
# Скорость плавного включения и слежения за игроком.
# Плавность движения фона за игроком и мягкого включения режима.
@export var smoothing: float = 4.0

var _background: Control
var _layers_root: Node2D
var _material: ShaderMaterial
var _blend: float = 0.0
var _shift := Vector2.ZERO


# Подключает цельный фон комнаты (TextureRect) и следит за настройкой режима.
func setup(background: Control) -> void:
	_background = background
	if not SettingsManager.pseudo_3d_changed.is_connected(_on_mode_changed):
		SettingsManager.pseudo_3d_changed.connect(_on_mode_changed)

	# Режим 2D ничего не создаёт и не меняет.
	if SettingsManager.pseudo_3d:
		_enter_pseudo_3d()
		_blend = 1.0


func _on_mode_changed(enabled: bool) -> void:
	if enabled:
		_enter_pseudo_3d()


func _process(delta: float) -> void:
	if _background == null:
		return

	var target := 1.0 if SettingsManager.pseudo_3d else 0.0
	_blend = move_toward(_blend, target, delta * smoothing * 0.5)

	# Режим 2D полностью восстановлен: возвращаем цельный фон, слои прячем.
	if _blend <= 0.0 and not SettingsManager.pseudo_3d:
		if _layers_root != null and _layers_root.visible:
			_layers_root.visible = false
			_background.visible = true
		return

	if _material != null:
		_update_shift(delta)


# Создаёт слои при первом включении и показывает их вместо цельного фона.
func _enter_pseudo_3d() -> void:
	if _background == null:
		return
	if _layers_root == null and not _create_layers():
		return

	_layers_root.visible = true
	_background.visible = false
	_update_shift(0.0)


func _create_layers() -> bool:
	var parent := _background.get_parent()
	if parent == null:
		return false

	var textures: Array[Texture2D] = []
	for path in LAYER_PATHS:
		var texture := load(path) as Texture2D
		if texture == null:
			push_warning("Не найден слой псевдо-3D: %s" % path)
			return false
		textures.append(texture)

	var size: Vector2 = textures[0].get_size()
	_material = ShaderMaterial.new()
	_material.shader = LAYER_SHADER
	var inner := inner_rect_px
	_material.set_shader_parameter("vanishing_point", (inner.position + inner.size * 0.5) / size)
	_material.set_shader_parameter("edge_depth", edge_depth)
	_material.set_shader_parameter("inner_rect", Vector4(
		inner.position.x / size.x,
		inner.position.y / size.y,
		inner.end.x / size.x,
		inner.end.y / size.y
	))

	_layers_root = Node2D.new()
	_layers_root.name = "Pseudo3DLayers"
	# Слои занимают то же место, что и цельный фон.
	_layers_root.position = _background.position
	parent.add_child(_layers_root)
	# Сразу после цельного фона: порядок рисования с остальными объектами комнаты не меняется.
	parent.move_child(_layers_root, _background.get_index() + 1)

	for texture in textures:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.material = _material
		_layers_root.add_child(sprite)
	return true


# Сдвиг задней стены зависит от положения Кира в комнате.
func _update_shift(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var offset := Vector2.ZERO
	if player != null:
		# Marker2D у C3 расположен у ног. Берём его, чтобы позиция фона
		# совпадала с точкой, по которой персонаж сортируется по z_index.
		var feet_marker := player.get_node_or_null("Marker2D") as Node2D
		var player_reference := feet_marker.global_position if feet_marker != null else player.global_position
		var rect: Rect2 = _background.get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			var normalized := (player_reference - rect.position) / rect.size
			offset = ((normalized - Vector2(0.5, 0.5)) * 2.0).clamp(Vector2(-1, -1), Vector2(1, 1))

	var target := Vector2(-offset.x * max_shift.x, -offset.y * max_shift.y)
	var weight := 1.0 if delta <= 0.0 else 1.0 - exp(-smoothing * delta)
	_shift = _shift.lerp(target, weight)
	_material.set_shader_parameter("shift", _shift * _blend)
