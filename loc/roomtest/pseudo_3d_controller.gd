extends Node

# Псевдо-3D для комнаты: пока включён режим, фон реагирует на положение Кира
# (точка схода, параллакс и перспектива). В режиме 2D материал снимается,
# и картинка полностью совпадает с прежней.

const ROOM_SHADER := preload("res://loc/roomtest/pseudo_3d_room.gdshader")

# Сила увеличения ближней (нижней) части фона.
@export var depth_strength: float = 0.28
# Насколько точка схода следует за игроком по горизонтали (0..1 от отклонения).
@export var vanishing_follow: float = 0.35
# Максимальный горизонтальный и вертикальный параллакс в долях ширины/высоты фона.
@export var parallax: Vector2 = Vector2(0.05, 0.02)
# Скорость плавного включения и слежения (чем больше, тем резче).
@export var smoothing: float = 5.0

var _background: CanvasItem
var _material: ShaderMaterial
# 0 — плоский фон, 1 — полный эффект. Плавно подтягивается к цели.
var _blend: float = 0.0
var _vanishing := Vector2(0.5, 0.3)
var _shift := Vector2.ZERO


# Подключает фон комнаты (TextureRect) и следит за настройкой режима.
func setup(background: CanvasItem) -> void:
	_background = background
	_material = ShaderMaterial.new()
	_material.shader = ROOM_SHADER

	if not SettingsManager.pseudo_3d_changed.is_connected(_on_mode_changed):
		SettingsManager.pseudo_3d_changed.connect(_on_mode_changed)

	# Если режим уже включён в настройках, эффект появляется сразу, без «въезда».
	if SettingsManager.pseudo_3d:
		_blend = 1.0
		_update_effect(0.0)
		_background.material = _material


func _on_mode_changed(enabled: bool) -> void:
	if enabled and _background != null:
		_background.material = _material


func _process(delta: float) -> void:
	if _background == null:
		return

	var target := 1.0 if SettingsManager.pseudo_3d else 0.0
	_blend = move_toward(_blend, target, delta * smoothing * 0.5)
	_update_effect(delta)

	# Режим 2D полностью восстановлен: убираем материал, чтобы фон рисовался как раньше.
	if _blend <= 0.0 and not SettingsManager.pseudo_3d and _background.material != null:
		_background.material = null


func _update_effect(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var offset := Vector2.ZERO
	if player != null and _background is Control:
		var rect: Rect2 = (_background as Control).get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			# Положение игрока в комнате от -1 до 1 по каждой оси.
			var normalized := (player.global_position - rect.position) / rect.size
			offset = ((normalized - Vector2(0.5, 0.5)) * 2.0).clamp(Vector2(-1, -1), Vector2(1, 1))

	var target_vanishing := Vector2(0.5 + offset.x * 0.5 * vanishing_follow, 0.3)
	var target_shift := Vector2(-offset.x * parallax.x, -offset.y * parallax.y)

	# При delta = 0 (первый кадр) значения ставятся сразу.
	var weight := 1.0 if delta <= 0.0 else 1.0 - exp(-smoothing * delta)
	_vanishing = _vanishing.lerp(target_vanishing, weight)
	_shift = _shift.lerp(target_shift, weight)

	_material.set_shader_parameter("vanishing_point", _vanishing)
	_material.set_shader_parameter("depth_strength", depth_strength * _blend)
	_material.set_shader_parameter("view_shift", _shift * _blend)
