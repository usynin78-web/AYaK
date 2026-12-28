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

var _background: Control
var _layers_root: Node2D
var _material: ShaderMaterial
var _blend: float = 0.0
var _shift := Vector2.ZERO
# Визуальные узлы предметов и NPC: их физические позиции не меняем,
# только сдвигаем отображение, чтобы коллизии и навигация остались прежними.
var _world_visuals: Dictionary = {}
var _room_root: Node2D
# Последнее состояние режима. Проверяем его напрямую, чтобы контроллер не зависел от сигнала,
# который может отсутствовать в другой/старой версии Autoload при мобильном экспорте.
var _last_pseudo_3d: bool = false


# Подключает цельный фон комнаты (TextureRect) и следит за настройкой режима.
func setup(background: Control) -> void:
	_background = background
	_room_root = background.get_parent() as Node2D
	# Не подключаемся к pseudo_3d_changed: режим отслеживается напрямую в _process,
	# поэтому контроллер не падает, если в мобильном Autoload нет этого сигнала.
	_last_pseudo_3d = SettingsManager.pseudo_3d
	# Режим 2D ничего не создаёт и не меняет.
	if _last_pseudo_3d:
		_enter_pseudo_3d()
		_blend = 1.0


func _on_mode_changed(enabled: bool) -> void:
	# Включаем/выключаем все слои в одном кадре, без постепенного нарастания.
	_blend = 1.0 if enabled else 0.0
	if enabled:
		_enter_pseudo_3d()
	else:
		if _layers_root != null:
			_layers_root.visible = false
		_background.visible = true


func _process(_delta: float) -> void:
	if _background == null:
		return

	# Отслеживаем переключение режима напрямую, без сигнала Autoload.
	# Это также работает, если сигнал отсутствует в мобильной сборке.
	if SettingsManager.pseudo_3d != _last_pseudo_3d:
		_last_pseudo_3d = SettingsManager.pseudo_3d
		_on_mode_changed(_last_pseudo_3d)

	# Положение слоёв пересчитывается каждый кадр без сглаживания и инерции.
	if SettingsManager.pseudo_3d and _material != null:
		_update_shift()
		_update_world_visuals()
	else:
		_restore_world_visuals()


# Создаёт слои при первом включении и показывает их вместо цельного фона.
func _enter_pseudo_3d() -> void:
	if _background == null:
		return
	if _layers_root == null and not _create_layers():
		return

	_layers_root.visible = true
	_background.visible = false
	_update_shift()
	_update_world_visuals()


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


# Сдвиг задней стены напрямую зависит от текущего положения Кира.
# Без lerp/сглаживания фон не отстаёт ни при начале, ни при остановке движения.
func _update_shift() -> void:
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

	# Целевое значение применяется сразу, без плавного догоняющего движения.
	_shift = Vector2(-offset.x * max_shift.x, -offset.y * max_shift.y)
	_material.set_shader_parameter("shift", _shift * _blend)


# Обновляет перспективный сдвиг визуальных частей предметов, NPC и декора.
# Физические корни и коллизии остаются на исходных координатах, поэтому
# взаимодействие, навигация и столкновения не ломаются.
func _update_world_visuals() -> void:
	if _room_root == null or _background == null:
		return

	# Сканируем комнату, чтобы подхватывать и динамически появившиеся предметы.
	var visuals: Array[Node2D] = []
	_collect_visual_nodes(_room_root, visuals)
	var room_rect: Rect2 = _background.get_global_rect()
	if room_rect.size.x <= 0.0 or room_rect.size.y <= 0.0:
		return

	for visual in visuals:
		if not is_instance_valid(visual) or visual == _layers_root:
			continue
		if not _world_visuals.has(visual):
			_world_visuals[visual] = Vector2.ZERO

		# Убираем сдвиг предыдущего кадра, чтобы не накапливать смещение.
		var previous_offset: Vector2 = _world_visuals[visual]
		visual.global_position -= previous_offset

		var uv := (visual.global_position - room_rect.position) / room_rect.size
		var q := _depth_ratio(uv)
		var weight := clampf((q - edge_depth) / (1.0 - edge_depth), 0.0, 1.0)
		# Слои фона смещаются в экранных пикселях; предметы получают такой же
		# сдвиг, но с коэффициентом своей глубины в комнате.
		var new_offset := _shift * room_rect.size * weight * _blend
		visual.global_position += new_offset
		_world_visuals[visual] = new_offset


# Собирает Sprite2D и AnimatedSprite2D по всей комнате, включая дочерние сцены.
func _collect_visual_nodes(node: Node, result: Array[Node2D]) -> void:
	# Сам псевдо-3D фон уже двигается шейдером, не применяем к нему второй сдвиг.
	if node == _layers_root:
		return
	for child in node.get_children():
		if child is Sprite2D or child is AnimatedSprite2D:
			result.append(child as Node2D)
		_collect_visual_nodes(child, result)


# Определяет глубину точки относительно задней стены и точки схода.
func _depth_ratio(uv: Vector2) -> float:
	var inner := Vector4(
		inner_rect_px.position.x / 2560.0,
		inner_rect_px.position.y / 1783.0,
		inner_rect_px.end.x / 2560.0,
		inner_rect_px.end.y / 1783.0
	)
	var vanishing := Vector2((inner.x + inner.z) * 0.5, (inner.y + inner.w) * 0.5)
	var d := uv - vanishing
	var tx := 100000.0
	var ty := 100000.0
	if absf(d.x) > 0.00001:
		tx = ((inner.z if d.x > 0.0 else inner.x) - vanishing.x) / d.x
	if absf(d.y) > 0.00001:
		ty = ((inner.w if d.y > 0.0 else inner.y) - vanishing.y) / d.y
	return clampf(minf(tx, ty), 0.0, 1.0)


# При выключении режима возвращает предметы и NPC к обычному отображению 2D.
func _restore_world_visuals() -> void:
	for visual in _world_visuals.keys():
		if is_instance_valid(visual):
			visual.global_position -= _world_visuals[visual]
	_world_visuals.clear()
