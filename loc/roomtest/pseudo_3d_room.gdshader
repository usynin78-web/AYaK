shader_type canvas_item;

// Совместимый шейдер для старого pseudo_3d_controller.gd.
// Если старый контроллер ещё открыт или загружается сценой, ресурс больше не отсутствует.
// Текущая многослойная реализация использует pseudo_3d_layers.gdshader.

uniform float depth_strength : hint_range(0.0, 1.0) = 0.28;
uniform vec2 vanishing_point = vec2(0.5, 0.3);
uniform vec2 view_shift = vec2(0.0);

void fragment() {
	vec2 from_vp = UV - vanishing_point;
	float depth = clamp(length(from_vp) * 1.2, 0.0, 1.0);
	vec2 sample_uv = UV - view_shift * depth * depth_strength;
	COLOR = texture(TEXTURE, sample_uv);
}
