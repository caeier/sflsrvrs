extends Control

## Procedural vector icon renderer for all 11 weapons, 11 distinct evolved forms, 12 passives,
## and fallback consumables. Uses our cohesive Midnight Slate / Ice-Cyan / Molten Gold palette.

var icon_id: String = ""
var is_evolved: bool = false
var is_empty_slot: bool = false
var _configured: bool = false


func configure(p_icon_id: String, p_evolved: bool = false, p_size: float = 28.0) -> void:
	var target_min := Vector2(p_size, p_size)
	if _configured and icon_id == p_icon_id and is_evolved == p_evolved and custom_minimum_size == target_min:
		return
	_configured = true
	icon_id = p_icon_id
	is_evolved = p_evolved
	is_empty_slot = (p_icon_id == "")
	custom_minimum_size = target_min
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s <= 0.0:
		s = minf(custom_minimum_size.x, custom_minimum_size.y)
	if s <= 0.0:
		return

	var c: Vector2 = size * 0.5
	var r: float = s * 0.44

	if is_empty_slot:
		var empty_rect := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
		draw_rect(empty_rect, Color(0.05, 0.07, 0.11, 0.45))
		draw_rect(empty_rect, Color(0.24, 0.32, 0.46, 0.24), false, 1.0)
		return

	var bg_col := Color(0.09, 0.12, 0.19, 0.92)
	var border_col := Color(0.32, 0.78, 0.98, 0.72)
	var fg := Color(0.84, 0.95, 1.0)
	var accent := Color(0.30, 0.80, 0.98)

	if is_evolved:
		bg_col = Color(0.18, 0.11, 0.06, 0.96)
		border_col = Color(1.0, 0.80, 0.24, 0.96)
		fg = Color(1.0, 0.95, 0.78)
		accent = Color(1.0, 0.72, 0.18)
	elif _is_passive_id(icon_id):
		border_col = Color(0.54, 0.64, 0.82, 0.68)
		fg = Color(0.84, 0.90, 0.98)
		accent = Color(0.52, 0.72, 0.94)

	var frame := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
	draw_rect(frame, bg_col)
	draw_rect(frame, border_col, false, 1.5 if not is_evolved else 2.0)

	match icon_id:
		"magic_wand":
			if is_evolved:
				# Holy Wand: Crowned golden scepter + dual orbital stars
				draw_line(c + Vector2(-r * 0.58, r * 0.58), c + Vector2(r * 0.32, -r * 0.32), accent, maxf(2.2, s * 0.09))
				draw_line(c + Vector2(-r * 0.10, -r * 0.40), c + Vector2(r * 0.40, r * 0.10), fg, maxf(1.6, s * 0.07))
				_draw_star(c + Vector2(r * 0.38, -r * 0.38), r * 0.44, r * 0.18, 6, fg)
				_draw_star(c + Vector2(-r * 0.44, -r * 0.36), r * 0.20, r * 0.08, 4, accent)
			else:
				draw_line(c + Vector2(-r * 0.55, r * 0.55), c + Vector2(r * 0.35, -r * 0.35), accent, maxf(1.8, s * 0.08))
				_draw_star(c + Vector2(r * 0.38, -r * 0.38), r * 0.38, r * 0.16, 4, fg)
		"whip":
			if is_evolved:
				# Bloody Tear: Serrated crimson-gold thorned lash
				draw_arc(c + Vector2(-r * 0.05, r * 0.10), r * 0.64, -PI * 0.90, PI * 0.25, 16, Color(0.96, 0.28, 0.38), maxf(2.4, s * 0.10))
				draw_arc(c + Vector2(-r * 0.05, r * 0.10), r * 0.46, -PI * 0.70, PI * 0.15, 12, fg, maxf(1.6, s * 0.06))
				draw_circle(c + Vector2(r * 0.50, r * 0.32), r * 0.16, Color(1.0, 0.34, 0.42))
				draw_line(c + Vector2(-r * 0.66, r * 0.54), c + Vector2(-r * 0.32, r * 0.20), accent, maxf(2.6, s * 0.12))
			else:
				draw_arc(c + Vector2(-r * 0.1, r * 0.15), r * 0.62, -PI * 0.85, PI * 0.15, 16, fg, maxf(1.8, s * 0.08))
				draw_line(c + Vector2(-r * 0.65, r * 0.55), c + Vector2(-r * 0.35, r * 0.25), accent, maxf(2.4, s * 0.11))
		"knife":
			if is_evolved:
				# Thousand Edge: Triple fan of golden daggers
				for off_i in [-1, 0, 1]:
					var o := Vector2(float(off_i) * r * 0.26, absf(float(off_i)) * r * 0.10)
					var tri := PackedVector2Array([
						c + o + Vector2(r * 0.56, -r * 0.56),
						c + o + Vector2(r * 0.08, r * 0.12),
						c + o + Vector2(-r * 0.12, -r * 0.08),
					])
					draw_colored_polygon(tri, fg if off_i == 0 else accent)
			else:
				var blade := PackedVector2Array([
					c + Vector2(r * 0.62, -r * 0.62),
					c + Vector2(r * 0.05, r * 0.22),
					c + Vector2(-r * 0.22, -r * 0.05),
				])
				draw_colored_polygon(blade, fg)
				draw_line(c + Vector2(-r * 0.58, r * 0.58), c + Vector2(-r * 0.12, r * 0.12), accent, maxf(2.0, s * 0.09))
		"axe":
			if is_evolved:
				# Death Spiral: Sweeping full reaper scythe blade
				draw_line(c + Vector2(-r * 0.54, r * 0.66), c + Vector2(r * 0.20, -r * 0.60), accent, maxf(2.0, s * 0.09))
				var scythe := PackedVector2Array([
					c + Vector2(-r * 0.42, -r * 0.62),
					c + Vector2(r * 0.58, -r * 0.50),
					c + Vector2(r * 0.64, r * 0.20),
					c + Vector2(r * 0.20, -r * 0.22),
				])
				draw_colored_polygon(scythe, fg)
				draw_arc(c + Vector2(r * 0.02, -r * 0.12), r * 0.60, -PI * 0.62, PI * 0.16, 12, Color.WHITE, 1.5)
			else:
				draw_line(c + Vector2(-r * 0.45, r * 0.62), c + Vector2(r * 0.35, -r * 0.52), accent, maxf(1.8, s * 0.08))
				var head := PackedVector2Array([
					c + Vector2(r * 0.05, -r * 0.25),
					c + Vector2(r * 0.62, -r * 0.55),
					c + Vector2(r * 0.58, r * 0.15),
					c + Vector2(r * 0.08, -r * 0.05),
				])
				draw_colored_polygon(head, fg)
		"cross":
			if is_evolved:
				# Heaven Sword: Winged celestial broadsword
				var sword := PackedVector2Array([
					c + Vector2(0.0, -r * 0.78),
					c + Vector2(r * 0.18, r * 0.25),
					c + Vector2(-r * 0.18, r * 0.25),
				])
				draw_colored_polygon(sword, fg)
				draw_line(c + Vector2(-r * 0.52, r * 0.24), c + Vector2(r * 0.52, r * 0.24), accent, maxf(2.4, s * 0.10))
				draw_line(c + Vector2(0.0, r * 0.24), c + Vector2(0.0, r * 0.68), accent, maxf(2.2, s * 0.10))
				draw_line(c + Vector2(-r * 0.62, -r * 0.18), c + Vector2(-r * 0.20, r * 0.08), Color.WHITE, 1.6)
				draw_line(c + Vector2(r * 0.62, -r * 0.18), c + Vector2(r * 0.20, r * 0.08), Color.WHITE, 1.6)
			else:
				var w: float = maxf(2.2, s * 0.13)
				draw_line(c + Vector2(0.0, -r * 0.68), c + Vector2(0.0, r * 0.68), fg, w)
				draw_line(c + Vector2(-r * 0.54, -r * 0.14), c + Vector2(r * 0.54, -r * 0.14), fg, w)
				draw_circle(c + Vector2(0.0, -r * 0.14), r * 0.15, accent)
		"king_bible":
			if is_evolved:
				# Unholy Vespers: Crimson-gold horned grimoire with central star seal
				var book_e := Rect2(c - Vector2(r * 0.60, r * 0.48), Vector2(r * 1.20, r * 0.96))
				draw_rect(book_e, Color(0.58, 0.14, 0.24))
				draw_rect(book_e, accent, false, 1.8)
				_draw_star(c + Vector2(r * 0.12, 0.0), r * 0.30, r * 0.13, 5, fg)
				draw_line(c + Vector2(-r * 0.24, -r * 0.48), c + Vector2(-r * 0.24, r * 0.48), accent, 2.0)
			else:
				var book := Rect2(c - Vector2(r * 0.58, r * 0.46), Vector2(r * 1.16, r * 0.92))
				draw_rect(book, accent)
				draw_rect(Rect2(book.position + Vector2(2.0, 2.0), book.size - Vector2(4.0, 4.0)), Color(0.08, 0.11, 0.18))
				draw_line(c + Vector2(0.0, -r * 0.46), c + Vector2(0.0, r * 0.46), fg, 1.5)
				draw_circle(c + Vector2(r * 0.28, 0.0), r * 0.14, fg)
		"fire_wand":
			draw_line(c + Vector2(-r * 0.54, r * 0.54), c + Vector2(r * 0.18, -r * 0.18), Color(0.76, 0.62, 0.34) if is_evolved else Color(0.72, 0.80, 0.94), maxf(2.0, s * 0.09))
			if is_evolved:
				# Hellfire: Tri-tongue solar meteor engulfing head
				_draw_star(c + Vector2(r * 0.24, -r * 0.24), r * 0.56, r * 0.26, 7, Color(1.0, 0.42, 0.14))
				draw_circle(c + Vector2(r * 0.24, -r * 0.24), r * 0.24, Color(1.0, 0.95, 0.68))
			else:
				var flame := PackedVector2Array([
					c + Vector2(r * 0.64, -r * 0.64),
					c + Vector2(r * 0.48, -r * 0.05),
					c + Vector2(r * 0.08, -r * 0.15),
					c + Vector2(r * 0.10, -r * 0.52),
				])
				draw_colored_polygon(flame, Color(0.98, 0.48, 0.22))
				draw_circle(c + Vector2(r * 0.34, -r * 0.34), r * 0.14, Color(1.0, 0.88, 0.55))
		"garlic":
			if is_evolved:
				# Soul Eater: Obsidian-gold skull silhouette inside pulsing soul ring
				draw_arc(c, r * 0.74, 0.0, TAU, 24, accent, 2.0)
				draw_circle(c + Vector2(0.0, -r * 0.06), r * 0.42, Color(0.24, 0.16, 0.26))
				draw_circle(c + Vector2(-r * 0.16, -r * 0.06), r * 0.10, Color(1.0, 0.42, 0.48))
				draw_circle(c + Vector2(r * 0.16, -r * 0.06), r * 0.10, Color(1.0, 0.42, 0.48))
				draw_rect(Rect2(c + Vector2(-r * 0.22, r * 0.24), Vector2(r * 0.44, r * 0.20)), fg)
			else:
				draw_circle(c + Vector2(0.0, r * 0.1), r * 0.46, Color(accent.r, accent.g, accent.b, 0.28))
				draw_circle(c + Vector2(0.0, r * 0.12), r * 0.32, fg)
				draw_line(c + Vector2(0.0, -r * 0.2), c + Vector2(0.0, -r * 0.55), fg, 2.0)
				draw_arc(c, r * 0.72, 0.0, TAU, 20, accent, 1.3)
		"santa_water":
			if is_evolved:
				# La Borra: Golden chalice overflowing with starlight
				var cup := PackedVector2Array([
					c + Vector2(-r * 0.50, -r * 0.36),
					c + Vector2(r * 0.50, -r * 0.36),
					c + Vector2(r * 0.22, r * 0.20),
					c + Vector2(-r * 0.22, r * 0.20),
				])
				draw_colored_polygon(cup, accent)
				draw_line(c + Vector2(0.0, r * 0.20), c + Vector2(0.0, r * 0.58), fg, 2.4)
				draw_line(c + Vector2(-r * 0.34, r * 0.58), c + Vector2(r * 0.34, r * 0.58), fg, 2.4)
				draw_circle(c + Vector2(-r * 0.18, -r * 0.54), r * 0.14, Color(0.55, 0.92, 1.0))
				draw_circle(c + Vector2(r * 0.18, -r * 0.48), r * 0.11, Color.WHITE)
			else:
				var flask := PackedVector2Array([
					c + Vector2(-r * 0.18, -r * 0.55),
					c + Vector2(r * 0.18, -r * 0.55),
					c + Vector2(r * 0.48, r * 0.45),
					c + Vector2(-r * 0.48, r * 0.45),
				])
				draw_colored_polygon(flask, Color(accent.r, accent.g, accent.b, 0.55))
				draw_polyline(PackedVector2Array([flask[0], flask[1], flask[2], flask[3], flask[0]]), fg, 1.6)
				draw_circle(c + Vector2(0.0, r * 0.18), r * 0.18, fg)
		"lightning_ring":
			if is_evolved:
				# Thunder Loop: Concentric dual storm rings + crossed twin golden bolts
				draw_arc(c, r * 0.70, 0.0, TAU, 24, accent, 2.0)
				draw_arc(c, r * 0.42, 0.0, TAU, 18, Color(0.55, 0.92, 1.0), 1.5)
				draw_line(c + Vector2(-r * 0.24, -r * 0.56), c + Vector2(r * 0.06, -r * 0.04), fg, 2.4)
				draw_line(c + Vector2(r * 0.06, -r * 0.04), c + Vector2(-r * 0.12, r * 0.02), fg, 2.2)
				draw_line(c + Vector2(-r * 0.12, r * 0.02), c + Vector2(r * 0.26, r * 0.56), fg, 2.4)
			else:
				draw_arc(c, r * 0.64, 0.0, TAU, 24, accent, 1.8)
				var bolt := PackedVector2Array([
					c + Vector2(r * 0.15, -r * 0.52),
					c + Vector2(-r * 0.22, r * 0.02),
					c + Vector2(r * 0.06, r * 0.02),
					c + Vector2(-r * 0.18, r * 0.52),
					c + Vector2(r * 0.24, -r * 0.06),
					c + Vector2(-r * 0.04, -r * 0.06),
				])
				draw_colored_polygon(bolt, fg)
		"runetracer":
			if is_evolved:
				# NO FUTURE: Exploding laser beams radiating from bright core prism
				draw_line(c + Vector2(-r * 0.66, -r * 0.44), c + Vector2(r * 0.66, r * 0.44), accent, 2.0)
				draw_line(c + Vector2(-r * 0.66, r * 0.44), c + Vector2(r * 0.66, -r * 0.44), accent, 2.0)
				_draw_star(c, r * 0.48, r * 0.20, 4, fg)
				draw_circle(c, r * 0.16, Color(0.45, 0.92, 1.0))
			else:
				var diam := PackedVector2Array([
					c + Vector2(0.0, -r * 0.65),
					c + Vector2(r * 0.52, 0.0),
					c + Vector2(0.0, r * 0.65),
					c + Vector2(-r * 0.52, 0.0),
				])
				draw_colored_polygon(diam, Color(accent.r, accent.g, accent.b, 0.4))
				draw_polyline(PackedVector2Array([diam[0], diam[1], diam[2], diam[3], diam[0]]), fg, 1.8)
				draw_circle(c, r * 0.16, fg)
		"spinach":
			draw_circle(c + Vector2(-r * 0.16, r * 0.04), r * 0.34, Color(0.28, 0.84, 0.54))
			draw_circle(c + Vector2(r * 0.18, -r * 0.16), r * 0.30, Color(0.46, 0.94, 0.66))
			draw_line(c + Vector2(-r * 0.42, r * 0.52), c + Vector2(r * 0.30, -r * 0.28), fg, 1.8)
		"empty_tome":
			var p_l := PackedVector2Array([c + Vector2(-r * 0.58, -r * 0.36), c + Vector2(-r * 0.04, -r * 0.46), c + Vector2(-r * 0.04, r * 0.46), c + Vector2(-r * 0.58, r * 0.36)])
			var p_r := PackedVector2Array([c + Vector2(r * 0.04, -r * 0.46), c + Vector2(r * 0.58, -r * 0.36), c + Vector2(r * 0.58, r * 0.36), c + Vector2(r * 0.04, r * 0.46)])
			draw_colored_polygon(p_l, fg)
			draw_colored_polygon(p_r, accent)
			draw_line(c + Vector2(0.0, -r * 0.48), c + Vector2(0.0, r * 0.48), Color(0.08, 0.12, 0.18), 2.0)
		"duplicator":
			draw_arc(c + Vector2(-r * 0.22, 0.0), r * 0.34, 0.0, TAU, 18, fg, 2.0)
			draw_arc(c + Vector2(r * 0.22, 0.0), r * 0.34, 0.0, TAU, 18, accent, 2.0)
		"wings":
			var wing := PackedVector2Array([
				c + Vector2(-r * 0.55, r * 0.32),
				c + Vector2(-r * 0.25, -r * 0.55),
				c + Vector2(r * 0.62, -r * 0.25),
				c + Vector2(r * 0.15, r * 0.38),
			])
			draw_colored_polygon(wing, fg)
		"attractorb":
			draw_arc(c + Vector2(0.0, -r * 0.08), r * 0.46, 0.0, PI, 18, accent, maxf(2.4, s * 0.11))
			draw_line(c + Vector2(-r * 0.46, -r * 0.08), c + Vector2(-r * 0.46, -r * 0.48), fg, maxf(2.4, s * 0.11))
			draw_line(c + Vector2(r * 0.46, -r * 0.08), c + Vector2(r * 0.46, -r * 0.48), fg, maxf(2.4, s * 0.11))
		"hollow_heart":
			var heart := PackedVector2Array([
				c + Vector2(0.0, r * 0.58),
				c + Vector2(-r * 0.56, -r * 0.06),
				c + Vector2(-r * 0.28, -r * 0.46),
				c + Vector2(0.0, -r * 0.18),
				c + Vector2(r * 0.28, -r * 0.46),
				c + Vector2(r * 0.56, -r * 0.06),
			])
			draw_colored_polygon(heart, Color(0.86, 0.26, 0.36))
			draw_polyline(PackedVector2Array([heart[0], heart[1], heart[2], heart[3], heart[4], heart[5], heart[0]]), fg, 1.5)
		"pummarola":
			draw_circle(c + Vector2(0.0, r * 0.08), r * 0.42, Color(0.90, 0.30, 0.36))
			draw_circle(c + Vector2(-r * 0.12, -r * 0.05), r * 0.12, Color(1.0, 0.80, 0.82))
			draw_line(c + Vector2(0.0, -r * 0.34), c + Vector2(r * 0.14, -r * 0.56), Color(0.45, 0.90, 0.62), 2.0)
		"spellbinder":
			var top_tri := PackedVector2Array([c + Vector2(-r * 0.42, -r * 0.52), c + Vector2(r * 0.42, -r * 0.52), c])
			var bot_tri := PackedVector2Array([c, c + Vector2(-r * 0.42, r * 0.52), c + Vector2(r * 0.42, r * 0.52)])
			draw_colored_polygon(top_tri, accent)
			draw_colored_polygon(bot_tri, fg)
		"candelabrador":
			draw_line(c + Vector2(0.0, -r * 0.25), c + Vector2(0.0, r * 0.58), fg, 2.0)
			draw_line(c + Vector2(-r * 0.46, r * 0.05), c + Vector2(r * 0.46, r * 0.05), fg, 2.0)
			draw_circle(c + Vector2(-r * 0.46, -r * 0.24), r * 0.14, Color(1.0, 0.72, 0.28))
			draw_circle(c + Vector2(0.0, -r * 0.44), r * 0.16, Color(1.0, 0.78, 0.32))
			draw_circle(c + Vector2(r * 0.46, -r * 0.24), r * 0.14, Color(1.0, 0.72, 0.28))
		"bracer":
			var cuff := PackedVector2Array([
				c + Vector2(-r * 0.48, -r * 0.44),
				c + Vector2(r * 0.48, -r * 0.44),
				c + Vector2(r * 0.34, r * 0.50),
				c + Vector2(-r * 0.34, r * 0.50),
			])
			draw_colored_polygon(cuff, accent)
			draw_polyline(PackedVector2Array([cuff[0], cuff[1], cuff[2], cuff[3], cuff[0]]), fg, 1.5)
			draw_line(c + Vector2(-r * 0.40, -r * 0.10), c + Vector2(r * 0.40, -r * 0.10), Color(1.0, 0.84, 0.32), 2.0)
		"clover":
			var d: float = r * 0.22
			var col_leaf := Color(0.32, 0.90, 0.64)
			draw_line(c + Vector2(0.0, r * 0.06), c + Vector2(-r * 0.10, r * 0.62), Color(0.22, 0.66, 0.44), 2.0)
			draw_circle(c + Vector2(-d, -d * 0.65), d, col_leaf)
			draw_circle(c + Vector2(d, -d * 0.65), d, col_leaf)
			draw_circle(c + Vector2(-d, d * 0.45), d, col_leaf)
			draw_circle(c + Vector2(d, d * 0.45), d, col_leaf)
		"armor":
			var shield := PackedVector2Array([
				c + Vector2(-r * 0.48, -r * 0.52),
				c + Vector2(r * 0.48, -r * 0.52),
				c + Vector2(r * 0.48, r * 0.08),
				c + Vector2(0.0, r * 0.60),
				c + Vector2(-r * 0.48, r * 0.08),
			])
			draw_colored_polygon(shield, accent)
			draw_polyline(PackedVector2Array([shield[0], shield[1], shield[2], shield[3], shield[4], shield[0]]), fg, 1.6)
		"_floor_chicken":
			draw_circle(c + Vector2(-r * 0.1, -r * 0.05), r * 0.42, Color(0.94, 0.56, 0.34))
			draw_line(c + Vector2(r * 0.2, r * 0.2), c + Vector2(r * 0.52, r * 0.52), Color(0.95, 0.92, 0.86), 3.0)
		"_coin_bag":
			draw_circle(c + Vector2(0.0, r * 0.1), r * 0.45, Color(1.0, 0.80, 0.24))
			draw_circle(c, r * 0.18, Color(0.98, 0.96, 0.72))
		_:
			draw_circle(c, r * 0.45, accent)


func _draw_star(center: Vector2, outer_r: float, inner_r: float, pts_count: int, col: Color) -> void:
	var pts := PackedVector2Array()
	var total: int = pts_count * 2
	for i in range(total):
		var a: float = (TAU * float(i) / float(total))
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2.from_angle(a) * rad)
	draw_colored_polygon(pts, col)


func _is_passive_id(id: String) -> bool:
	return id in [
		"spinach", "empty_tome", "duplicator", "wings", "attractorb", "hollow_heart",
		"pummarola", "spellbinder", "candelabrador", "bracer", "clover", "armor"
	]
