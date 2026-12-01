# scripts/ui/SchaleUITheme.gd
class_name SchaleUITheme
extends RefCounted

const THEME_PATH: String = "res://assets/ui/ba_clean_theme.tres"

static func get_or_build_theme() -> Theme:
	if ResourceLoader.exists(THEME_PATH):
		var loaded := ResourceLoader.load(THEME_PATH) as Theme
		if loaded != null:
			return loaded
	return build_theme()

static func build_theme() -> Theme:
	var theme := Theme.new()

	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "Arial"])
	sys_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	theme.default_font = sys_font
	theme.default_font_size = 15

	# Shared Schale Light Card Panel
	var card_panel := StyleBoxFlat.new()
	card_panel.bg_color = Color(0.953, 0.976, 0.996, 0.98)
	card_panel.border_color = Color(0.094, 0.596, 0.961, 1.0)
	card_panel.set_border_width_all(2)
	card_panel.set_corner_radius_all(10)
	card_panel.set_content_margin_all(14)
	card_panel.shadow_color = Color(0.05, 0.14, 0.28, 0.20)
	card_panel.shadow_size = 6
	card_panel.shadow_offset = Vector2(0, 3)
	theme.set_stylebox("panel", "PanelContainer", card_panel)

	# Sub-card variation
	var sub_card := StyleBoxFlat.new()
	sub_card.bg_color = Color(0.898, 0.945, 0.992, 0.96)
	sub_card.border_color = Color(0.66, 0.81, 0.95, 1.0)
	sub_card.set_border_width_all(2)
	sub_card.set_corner_radius_all(8)
	sub_card.set_content_margin_all(10)
	theme.set_type_variation("SchaleSubCard", "PanelContainer")
	theme.set_stylebox("panel", "SchaleSubCard", sub_card)

	# Dark Navy tech panel variation (for Tablet Frame / HUD headers / Map)
	var dark_panel := StyleBoxFlat.new()
	dark_panel.bg_color = Color(0.067, 0.118, 0.200, 0.95)
	dark_panel.border_color = Color(0.16, 0.72, 0.98, 0.95)
	dark_panel.set_border_width_all(2)
	dark_panel.set_corner_radius_all(10)
	dark_panel.set_content_margin_all(14)
	dark_panel.shadow_color = Color(0.02, 0.06, 0.12, 0.35)
	dark_panel.shadow_size = 8
	theme.set_type_variation("SchaleDarkPanel", "PanelContainer")
	theme.set_stylebox("panel", "SchaleDarkPanel", dark_panel)

	# Labels (Navy ink on default light panels)
	theme.set_color("font_color", "Label", Color(0.075, 0.137, 0.235, 1.0))
	theme.set_type_variation("SchaleLightLabel", "Label")
	theme.set_color("font_color", "SchaleLightLabel", Color(0.92, 0.97, 1.0, 1.0))
	theme.set_type_variation("SchaleTitleLabel", "Label")
	theme.set_color("font_color", "SchaleTitleLabel", Color(0.055, 0.36, 0.72, 1.0))
	theme.set_font_size("font_size", "SchaleTitleLabel", 20)

	# Standard Buttons (Schale Navy + Cyan border, crisp white text)
	var btn_normal := _make_btn_box(Color(0.106, 0.224, 0.380, 1.0), Color(0.20, 0.68, 0.98, 1.0))
	var btn_hover := _make_btn_box(Color(0.11, 0.45, 0.85, 1.0), Color(0.45, 0.86, 1.0, 1.0))
	var btn_pressed := _make_btn_box(Color(0.07, 0.30, 0.62, 1.0), Color(0.15, 0.75, 1.0, 1.0))
	var btn_disabled := _make_btn_box(Color(0.84, 0.89, 0.94, 1.0), Color(0.62, 0.71, 0.80, 1.0))
	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("focus", "Button", btn_hover)
	theme.set_stylebox("disabled", "Button", btn_disabled)
	theme.set_color("font_color", "Button", Color(0.96, 0.99, 1.0, 1.0))
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color(0.90, 0.96, 1.0, 1.0))
	theme.set_color("font_disabled_color", "Button", Color(0.32, 0.42, 0.52, 1.0))

	# Accent Parallelogram Button variation (Gold BA action button)
	var acc_norm := _make_btn_box(Color(0.99, 0.78, 0.16, 1.0), Color(0.84, 0.54, 0.0, 1.0), Vector2(-0.15, 0.0))
	var acc_hover := _make_btn_box(Color(1.0, 0.86, 0.32, 1.0), Color(0.96, 0.66, 0.05, 1.0), Vector2(-0.15, 0.0))
	var acc_press := _make_btn_box(Color(0.88, 0.65, 0.08, 1.0), Color(0.70, 0.42, 0.0, 1.0), Vector2(-0.15, 0.0))
	theme.set_type_variation("SchaleAccentButton", "Button")
	theme.set_stylebox("normal", "SchaleAccentButton", acc_norm)
	theme.set_stylebox("hover", "SchaleAccentButton", acc_hover)
	theme.set_stylebox("pressed", "SchaleAccentButton", acc_press)
	theme.set_stylebox("focus", "SchaleAccentButton", acc_hover)
	theme.set_color("font_color", "SchaleAccentButton", Color(0.075, 0.137, 0.235, 1.0))
	theme.set_color("font_hover_color", "SchaleAccentButton", Color(0.05, 0.10, 0.18, 1.0))
	theme.set_color("font_pressed_color", "SchaleAccentButton", Color(0.05, 0.10, 0.18, 1.0))

	# CheckBox on light background
	theme.set_color("font_color", "CheckBox", Color(0.075, 0.137, 0.235, 1.0))
	theme.set_color("font_hover_color", "CheckBox", Color(0.06, 0.42, 0.82, 1.0))
	theme.set_color("font_pressed_color", "CheckBox", Color(0.06, 0.42, 0.82, 1.0))
	theme.set_color("font_hover_pressed_color", "CheckBox", Color(0.06, 0.42, 0.82, 1.0))

	# TabBar (Schale cyan & navy)
	var tab_sel := _make_btn_box(Color(0.094, 0.596, 0.961, 1.0), Color(0.45, 0.88, 1.0, 1.0), Vector2(-0.10, 0.0))
	var tab_unsel := _make_btn_box(Color(0.11, 0.18, 0.30, 1.0), Color(0.24, 0.38, 0.56, 1.0), Vector2(-0.10, 0.0))
	var tab_hov := _make_btn_box(Color(0.16, 0.36, 0.58, 1.0), Color(0.32, 0.72, 0.96, 1.0), Vector2(-0.10, 0.0))
	theme.set_stylebox("tab_selected", "TabBar", tab_sel)
	theme.set_stylebox("tab_unselected", "TabBar", tab_unsel)
	theme.set_stylebox("tab_hovered", "TabBar", tab_hov)
	theme.set_color("font_selected_color", "TabBar", Color.WHITE)
	theme.set_color("font_unselected_color", "TabBar", Color(0.76, 0.86, 0.96, 1.0))
	theme.set_color("font_hovered_color", "TabBar", Color.WHITE)

	# ProgressBar
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.10, 0.16, 0.26, 0.92)
	pb_bg.border_color = Color(0.28, 0.56, 0.82, 0.90)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(5)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.10, 0.74, 0.98, 1.0)
	pb_fill.set_corner_radius_all(4)
	theme.set_stylebox("background", "ProgressBar", pb_bg)
	theme.set_stylebox("fill", "ProgressBar", pb_fill)
	theme.set_color("font_color", "ProgressBar", Color.WHITE)

	return theme

static func _make_btn_box(bg_col: Color, border_col: Color, skew_vec: Vector2 = Vector2.ZERO) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	sb.skew = skew_vec
	return sb
