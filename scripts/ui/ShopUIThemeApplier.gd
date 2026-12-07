# scripts/ui/ShopUIThemeApplier.gd
class_name ShopUIThemeApplier
extends RefCounted

const DEFAULTS_META_KEY: StringName = &"_shop_ui_defaults"
const APPLIED_META_KEY: StringName = &"_shop_ui_applied_theme"

const COLOR_KEYS: Array[String] = [
	"accent_color",
	"panel_bg_color",
	"header_bg_color",
	"title_color",
]

static func _capture_defaults(overlay: Control) -> Dictionary:
	if overlay == null or not is_instance_valid(overlay):
		return {}
	if overlay.has_meta(DEFAULTS_META_KEY):
		var ex: Variant = overlay.get_meta(DEFAULTS_META_KEY)
		if ex is Dictionary:
			return ex as Dictionary

	var main_panel := _find_main_panel(overlay)
	var header_panel := overlay.find_child("HeaderBannerPanel", true, false) as PanelContainer
	var tech_bg := overlay.find_child("TechBg", true, false) as ColorRect
	var title_lbl := _find_title_label(overlay)
	var credits_lbl := _find_credits_label(overlay)
	var status_lbl := _find_status_label(overlay)
	var dine_panel := overlay.find_child("DineInPanel", true, false) as PanelContainer

	var tech_params: Dictionary = {}
	if tech_bg != null and tech_bg.material is ShaderMaterial:
		var sm := (tech_bg.material as ShaderMaterial).duplicate() as ShaderMaterial
		tech_bg.material = sm
		tech_params = {
			"base_color": sm.get_shader_parameter(&"base_color"),
			"dot_color": sm.get_shader_parameter(&"dot_color"),
			"stripe_color": sm.get_shader_parameter(&"stripe_color"),
		}

	var defaults: Dictionary = {
		"theme": overlay.theme,
		"main_panel_has_sb": main_panel != null and main_panel.has_theme_stylebox_override(&"panel"),
		"main_panel_sb": main_panel.get_theme_stylebox(&"panel") if (main_panel != null and main_panel.has_theme_stylebox_override(&"panel")) else null,
		"header_panel_has_sb": header_panel != null and header_panel.has_theme_stylebox_override(&"panel"),
		"header_panel_sb": header_panel.get_theme_stylebox(&"panel") if (header_panel != null and header_panel.has_theme_stylebox_override(&"panel")) else null,
		"dine_panel_has_sb": dine_panel != null and dine_panel.has_theme_stylebox_override(&"panel"),
		"dine_panel_sb": dine_panel.get_theme_stylebox(&"panel") if (dine_panel != null and dine_panel.has_theme_stylebox_override(&"panel")) else null,
		"tech_bg_visible": tech_bg.visible if tech_bg != null else true,
		"tech_bg_params": tech_params,
		"title_text": title_lbl.text if title_lbl != null else "",
		"title_has_color": title_lbl != null and title_lbl.has_theme_color_override(&"font_color"),
		"title_color": title_lbl.get_theme_color(&"font_color") if title_lbl != null else Color.WHITE,
		"credits_has_color": credits_lbl != null and credits_lbl.has_theme_color_override(&"font_color"),
		"credits_color": credits_lbl.get_theme_color(&"font_color") if credits_lbl != null else Color.WHITE,
		"status_has_color": status_lbl != null and status_lbl.has_theme_color_override(&"font_color"),
		"status_color": status_lbl.get_theme_color(&"font_color") if status_lbl != null else Color.WHITE,
	}
	overlay.set_meta(DEFAULTS_META_KEY, defaults)
	return defaults

static func reset_to_defaults(overlay: Control) -> void:
	if overlay == null or not is_instance_valid(overlay):
		return
	var d: Dictionary = _capture_defaults(overlay)
	if d.is_empty():
		return

	overlay.theme = d.get("theme", null) as Theme

	var main_panel := _find_main_panel(overlay)
	if main_panel != null:
		if bool(d.get("main_panel_has_sb", false)):
			main_panel.add_theme_stylebox_override(&"panel", d.get("main_panel_sb", null) as StyleBox)
		else:
			main_panel.remove_theme_stylebox_override(&"panel")

	var header_panel := overlay.find_child("HeaderBannerPanel", true, false) as PanelContainer
	if header_panel != null:
		if bool(d.get("header_panel_has_sb", false)):
			header_panel.add_theme_stylebox_override(&"panel", d.get("header_panel_sb", null) as StyleBox)
		else:
			header_panel.remove_theme_stylebox_override(&"panel")

	var dine_panel := overlay.find_child("DineInPanel", true, false) as PanelContainer
	if dine_panel != null:
		if bool(d.get("dine_panel_has_sb", false)):
			dine_panel.add_theme_stylebox_override(&"panel", d.get("dine_panel_sb", null) as StyleBox)
		else:
			dine_panel.remove_theme_stylebox_override(&"panel")

	var tech_bg := overlay.find_child("TechBg", true, false) as ColorRect
	if tech_bg != null:
		tech_bg.visible = bool(d.get("tech_bg_visible", true))
		var tparams: Variant = d.get("tech_bg_params", {})
		if tech_bg.material is ShaderMaterial and tparams is Dictionary and not (tparams as Dictionary).is_empty():
			var sm := tech_bg.material as ShaderMaterial
			for pk in ["base_color", "dot_color", "stripe_color"]:
				if (tparams as Dictionary).has(pk) and (tparams as Dictionary)[pk] != null:
					sm.set_shader_parameter(StringName(pk), (tparams as Dictionary)[pk])

	var title_lbl := _find_title_label(overlay)
	if title_lbl != null:
		if bool(d.get("title_has_color", false)):
			title_lbl.add_theme_color_override(&"font_color", d.get("title_color", Color.WHITE))
		else:
			title_lbl.remove_theme_color_override(&"font_color")

	var credits_lbl := _find_credits_label(overlay)
	if credits_lbl != null:
		if bool(d.get("credits_has_color", false)):
			credits_lbl.add_theme_color_override(&"font_color", d.get("credits_color", Color.WHITE))
		else:
			credits_lbl.remove_theme_color_override(&"font_color")

	var status_lbl := _find_status_label(overlay)
	if status_lbl != null:
		if bool(d.get("status_has_color", false)):
			status_lbl.add_theme_color_override(&"font_color", d.get("status_color", Color.WHITE))
		else:
			status_lbl.remove_theme_color_override(&"font_color")

	for lname in ["ShopBadgeLabel", "ShopSubtitleLabel"]:
		var lbl := overlay.find_child(lname, true, false) as Label
		if lbl != null:
			lbl.text = ""
			lbl.visible = false
			lbl.remove_theme_color_override(&"font_color")

	for extra_lbl in ["DineInTitleLabel", "DailyApHintLabel", "TakeoutTitleLabel"]:
		var elbl := overlay.find_child(extra_lbl, true, false) as Label
		if elbl != null:
			elbl.remove_theme_color_override(&"font_color")

	var banner_rect := overlay.find_child("ShopBannerRect", true, false) as TextureRect
	if banner_rect != null:
		banner_rect.texture = null
		banner_rect.visible = false

	overlay.remove_meta(APPLIED_META_KEY)

static func apply_shop_theme(overlay: Control, shop_meta: Dictionary) -> Dictionary:
	var result: Dictionary = {
		"applied": false,
		"used_theme_resource": false,
		"theme_resource_path": "",
		"banner_loaded": false,
		"dark_panel": false,
		"accent_color": Color(0.13, 0.78, 1.0, 1.0),
		"panel_bg_color": Color(0.953, 0.976, 0.996, 0.99),
		"header_bg_color": Color(0.06, 0.15, 0.27, 1.0),
		"title_color": Color.WHITE,
		"badge_text": "",
	}
	if overlay == null or not is_instance_valid(overlay):
		return result

	reset_to_defaults(overlay)

	var ui_var: Variant = shop_meta.get("ui_theme", {})
	var ui: Dictionary = (ui_var as Dictionary) if (ui_var is Dictionary) else {}
	if ui.is_empty():
		return result

	var main_panel := _find_main_panel(overlay)
	var header_panel := overlay.find_child("HeaderBannerPanel", true, false) as PanelContainer
	var dine_panel := overlay.find_child("DineInPanel", true, false) as PanelContainer
	var tech_bg := overlay.find_child("TechBg", true, false) as ColorRect

	var has_custom_theme_res: bool = false
	var theme_path: String = str(ui.get("theme_resource_path", "")).strip_edges()
	if not theme_path.is_empty() and (ResourceLoader.exists(theme_path) or FileAccess.file_exists(theme_path)):
		var loaded_res: Resource = ResourceLoader.load(theme_path)
		if loaded_res is Theme:
			overlay.theme = loaded_res as Theme
			has_custom_theme_res = true
			result["used_theme_resource"] = true
			result["theme_resource_path"] = theme_path
			if tech_bg != null:
				tech_bg.visible = false

	var accent_col: Color = _parse_color(ui.get("accent_color", ""), Color(0.13, 0.78, 1.0, 1.0))
	var panel_col: Color = _parse_color(ui.get("panel_bg_color", ""), Color(0.953, 0.976, 0.996, 0.99))
	var header_col: Color = _parse_color(ui.get("header_bg_color", ""), Color(0.06, 0.15, 0.27, 1.0))
	var title_col: Color = _parse_color(ui.get("title_color", ""), Color.WHITE)
	var is_dark: bool = panel_col.get_luminance() < 0.45

	result["accent_color"] = accent_col
	result["panel_bg_color"] = panel_col
	result["header_bg_color"] = header_col
	result["title_color"] = title_col
	result["dark_panel"] = is_dark

	if main_panel != null and (not has_custom_theme_res or ui.has("panel_bg_color") or ui.has("accent_color")):
		var panel_sb := StyleBoxFlat.new()
		panel_sb.bg_color = panel_col
		panel_sb.border_color = accent_col
		panel_sb.set_border_width_all(2)
		panel_sb.set_corner_radius_all(10)
		panel_sb.set_content_margin_all(14.0)
		main_panel.add_theme_stylebox_override(&"panel", panel_sb)

	if tech_bg != null and not has_custom_theme_res:
		tech_bg.visible = true
		if tech_bg.material is ShaderMaterial:
			var sm := tech_bg.material as ShaderMaterial
			sm.set_shader_parameter(&"base_color", Color(panel_col.r, panel_col.g, panel_col.b, 0.99))
			sm.set_shader_parameter(&"dot_color", Color(accent_col.r, accent_col.g, accent_col.b, 0.14))
			sm.set_shader_parameter(&"stripe_color", Color(accent_col.r, accent_col.g, accent_col.b, 0.07))

	if header_panel != null:
		var hsb := StyleBoxFlat.new()
		hsb.bg_color = header_col
		hsb.border_color = accent_col
		hsb.border_width_bottom = 2
		hsb.set_corner_radius_all(6)
		hsb.content_margin_left = 10.0
		hsb.content_margin_right = 10.0
		hsb.content_margin_top = 8.0
		hsb.content_margin_bottom = 8.0
		header_panel.add_theme_stylebox_override(&"panel", hsb)

	if dine_panel != null:
		var dsb := StyleBoxFlat.new()
		dsb.bg_color = panel_col.lightened(0.08) if is_dark else panel_col.darkened(0.04)
		dsb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.72)
		dsb.set_border_width_all(1)
		dsb.set_corner_radius_all(8)
		dsb.set_content_margin_all(10.0)
		dine_panel.add_theme_stylebox_override(&"panel", dsb)

	var title_lbl := _find_title_label(overlay)
	if title_lbl != null:
		var htitle: String = str(ui.get("header_title", "")).strip_edges()
		if not htitle.is_empty():
			title_lbl.text = htitle
		elif not str(shop_meta.get("name", "")).strip_edges().is_empty():
			title_lbl.text = str(shop_meta.get("name", ""))
		title_lbl.add_theme_color_override(&"font_color", title_col)

	var badge_lbl := overlay.find_child("ShopBadgeLabel", true, false) as Label
	var badge_txt: String = str(ui.get("badge_text", "")).strip_edges()
	result["badge_text"] = badge_txt
	if badge_lbl != null:
		badge_lbl.text = badge_txt
		badge_lbl.visible = not badge_txt.is_empty()
		if not badge_txt.is_empty():
			badge_lbl.add_theme_color_override(&"font_color", accent_col.lightened(0.32) if header_col.get_luminance() < 0.45 else accent_col.darkened(0.25))

	var sub_lbl := overlay.find_child("ShopSubtitleLabel", true, false) as Label
	var sub_txt: String = str(ui.get("header_subtitle", "")).strip_edges()
	if sub_lbl != null:
		sub_lbl.text = sub_txt
		sub_lbl.visible = not sub_txt.is_empty()
		if not sub_txt.is_empty():
			sub_lbl.add_theme_color_override(&"font_color", Color(title_col.r, title_col.g, title_col.b, 0.86))

	var credits_lbl := _find_credits_label(overlay)
	if credits_lbl != null:
		var header_dark: bool = header_col.get_luminance() < 0.45
		credits_lbl.add_theme_color_override(&"font_color", Color(0.99, 0.82, 0.42, 1.0) if (header_panel != null and header_dark) else Color(0.75, 0.45, 0.05, 1.0))

	if is_dark:
		for dark_readable in ["DineInTitleLabel", "TakeoutTitleLabel"]:
			var dlbl := overlay.find_child(dark_readable, true, false) as Label
			if dlbl != null:
				dlbl.add_theme_color_override(&"font_color", Color(0.92, 0.95, 1.0, 1.0))
		var ap_lbl := overlay.find_child("DailyApHintLabel", true, false) as Label
		if ap_lbl != null:
			ap_lbl.add_theme_color_override(&"font_color", accent_col.lightened(0.28))

	var banner_rect := overlay.find_child("ShopBannerRect", true, false) as TextureRect
	var banner_path: String = str(ui.get("banner_texture_path", "")).strip_edges()
	if banner_rect != null:
		var tex: Texture2D = _load_banner_texture(banner_path)
		if tex != null:
			banner_rect.texture = tex
			banner_rect.visible = true
			result["banner_loaded"] = true
		else:
			banner_rect.texture = null
			banner_rect.visible = false

	result["applied"] = true
	overlay.set_meta(APPLIED_META_KEY, result.duplicate(true))
	return result

static func _parse_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String:
		var s: String = str(raw).strip_edges()
		if not s.is_empty() and Color.html_is_valid(s):
			return Color.html(s)
	return fallback

static func _load_banner_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(path) if (path.begins_with("res://") or path.begins_with("user://")) else path
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

static func _find_main_panel(overlay: Control) -> PanelContainer:
	for pname in ["ShopPanel", "RamenPanel"]:
		var p := overlay.find_child(pname, true, false) as PanelContainer
		if p != null:
			return p
	return null

static func _find_title_label(overlay: Control) -> Label:
	for lname in ["ShopTitleLabel", "RamenTitleLabel"]:
		var l := overlay.find_child(lname, true, false) as Label
		if l != null:
			return l
	return null

static func _find_credits_label(overlay: Control) -> Label:
	for lname in ["ShopCreditsLabel", "RamenCreditsLabel"]:
		var l := overlay.find_child(lname, true, false) as Label
		if l != null:
			return l
	return null

static func _find_status_label(overlay: Control) -> Label:
	for lname in ["ShopStatusLabel", "RamenStatusLabel"]:
		var l := overlay.find_child(lname, true, false) as Label
		if l != null:
			return l
	return null
