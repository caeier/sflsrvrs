extends Node2D

const GameBalance = preload("res://scripts/core/game_balance.gd")
const EnemyScript = preload("res://scripts/entities/enemy.gd")
const GemScript = preload("res://scripts/entities/xp_gem.gd")
const OrbScript = preload("res://scripts/entities/enemy_orb.gd")

## GPU-batched MultiMeshInstance2D renderer + Obsidian Sanctuary Courtyard floor shader.
## Reduces 650+ per-frame Node2D draw calls and Polygon allocations down to ~15 batched draw calls.

const GEM_CAPACITY: int = 512
const SHADOW_CAPACITY: int = 640
const PARTICLE_CAPACITY: int = 200
const ORB_CAPACITY: int = 256
const DEFAULT_ENEMY_CAP: int = 128

const _GEM_COL_BLUE: Color = Color(0.28, 0.72, 0.98)
const _GEM_COL_GREEN: Color = Color(0.24, 0.90, 0.60)
const _GEM_COL_RED: Color = Color(0.95, 0.28, 0.36)
const _ORB_BOSS_COL: Color = Color(1.0, 0.88, 0.24)
const _ORB_REG_COL: Color = Color(1.0, 0.69, 0.16)
const _FLASH_ON: Color = Color(1.0, 0.0, 0.0, 1.0)
const _FLASH_OFF: Color = Color(0.0, 0.0, 0.0, 1.0)


class BurstParticle extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE
	var radius: float = 3.0
	var life: float = 0.35
	var max_life: float = 0.35

const BG_SHADER_CODE: String = """
shader_type canvas_item;

varying vec2 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 wp = v_world_pos;

	// Running-bond flagstone masonry (112 x 56 px blocks, branchless fract)
	float row = floor(wp.y * (1.0 / 56.0));
	float offset_x = step(0.3, fract((row + 0.1) * 0.5)) * 56.0;
	vec2 st = wp + vec2(offset_x, 0.0);
	float col_id = floor(st.x * (1.0 / 112.0));
	vec2 tile_id = vec2(col_id, row);
	vec2 local = st - vec2(col_id * 112.0, row * 56.0);

	float h = hash21(tile_id);
	vec3 stone_col = mix(vec3(0.056, 0.072, 0.114), vec3(0.078, 0.098, 0.148), h);

	float bevel_top = step(local.y, 4.0) * step(2.0, local.y);
	float bevel_left = step(local.x, 4.0) * step(2.0, local.x);
	float shade_bot = step(52.0, local.y) * step(local.y, 54.0);
	stone_col += vec3(0.016, 0.022, 0.036) * max(bevel_top, bevel_left);
	stone_col -= vec3(0.012, 0.015, 0.024) * shade_bot;

	float mortar = clamp(step(local.x, 2.0) + step(local.y, 2.0), 0.0, 1.0);
	vec3 col = mix(stone_col, vec3(0.028, 0.036, 0.058), mortar * 0.85);

	// Sparse weathered astral sanctuary medallions (trig-free 8-axis spokes)
	vec2 macro_id = floor(wp * (1.0 / 448.0));
	float mh = hash21(macro_id + vec2(17.3, 9.1));
	if (mh > 0.52) {
		vec2 dv = wp - (macro_id + vec2(0.5)) * 448.0;
		float md = length(dv);
		if (md < 96.0) {
			float ring1 = smoothstep(3.0, 0.5, abs(md - 92.0));
			float ring2 = smoothstep(2.4, 0.4, abs(md - 64.0));
			vec2 adv = abs(dv);
			float sd = min(min(adv.x, adv.y), abs(adv.x - adv.y) * 0.70710678);
			float spoke = smoothstep(0.011 * md + 0.35, 0.0, sd) * step(34.0, md) * step(md, 92.0);
			float glyph = clamp(ring1 + ring2 * 0.75 + spoke * 0.45, 0.0, 1.0) * (1.0 - mortar * 0.7);
			col = mix(col, vec3(0.14, 0.28, 0.42), glyph * 0.24);
		}
	} else if (mh < 0.26) {
		float ph = hash21(tile_id + vec2(3.7, 11.9));
		if (ph > 0.84) {
			vec2 pc = vec2(22.0 + fract(ph * 17.3) * 68.0, 14.0 + fract(ph * 31.7) * 28.0);
			float pebble = smoothstep(4.5, 2.5, length(local - pc));
			col = mix(col, vec3(0.09, 0.15, 0.22), pebble * 0.45);
		}
	}

	float vd = length((UV - vec2(0.5)) * vec2(1.15, 1.0));
	float vig = smoothstep(0.32, 0.82, vd);
	col *= (1.0 - vig * 0.38);

	COLOR = vec4(col, 1.0);
}
"""

const TINT_FLASH_SHADER_CODE: String = """
shader_type canvas_item;

varying float v_flash;
varying float v_mode;

void vertex() {
	v_flash = INSTANCE_CUSTOM.r;
	v_mode = UV.x;
}

void fragment() {
	vec4 base = COLOR;
	if (v_mode > 0.75) {
		base = vec4(mix(base.rgb, vec3(1.0, 0.98, 0.90), 0.94), base.a);
	} else if (v_mode > 0.35) {
		base = vec4(1.0, 0.14, 0.44, base.a);
	}
	COLOR = vec4(mix(base.rgb, vec3(1.0), v_flash), base.a);
}
"""

const GEM_ORB_SHADER_CODE: String = """
shader_type canvas_item;

varying float v_mode;

void vertex() {
	v_mode = UV.x;
}

void fragment() {
	vec4 base = COLOR;
	if (v_mode > 0.75) {
		base = vec4(mix(base.rgb, vec3(1.0, 0.98, 0.90), 0.94), base.a);
	} else if (v_mode > 0.35) {
		base = vec4(1.0, 0.14, 0.44, base.a);
	}
	COLOR = base;
}
"""

var _bg_quad: MeshInstance2D
var _bg_mat: ShaderMaterial

var _shared_mat: ShaderMaterial
var _gem_orb_mat: ShaderMaterial

var _gems_mm: MultiMeshInstance2D
var _shadows_mm: MultiMeshInstance2D
var _orbs_mm: MultiMeshInstance2D
var _particles_mm: MultiMeshInstance2D
var _gems_mm_res: MultiMesh
var _shadows_mm_res: MultiMesh
var _orbs_mm_res: MultiMesh
var _particles_mm_res: MultiMesh

var _enemy_mms: Array[MultiMeshInstance2D] = []
var _enemy_mm_res: Array[MultiMesh] = []
var _enemy_rot_mode: PackedInt32Array = PackedInt32Array()
var _enemy_vis_counts: PackedInt32Array = PackedInt32Array()

var _overlay_node: Node2D
var _enemies_ref: Array = []
var _cam_center: Vector2 = Vector2.ZERO
var _half_vp: Vector2 = Vector2(720.0, 440.0)


func build_layers(parent_arena: Node2D, before_entities_callback: Callable) -> void:
	# 1. Backdrop courtyard floor (explicit 2D unit quad avoids 3D QuadMesh Y-flip!)
	_bg_quad = MeshInstance2D.new()
	_bg_quad.mesh = _build_bg_quad_mesh()
	_bg_quad.scale = Vector2(1600.0, 1000.0)
	var bg_shader := Shader.new()
	bg_shader.code = BG_SHADER_CODE
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = bg_shader
	_bg_quad.material = _bg_mat
	parent_arena.add_child(_bg_quad)

	var tf_shader := Shader.new()
	tf_shader.code = TINT_FLASH_SHADER_CODE
	_shared_mat = ShaderMaterial.new()
	_shared_mat.shader = tf_shader

	var go_shader := Shader.new()
	go_shader.code = GEM_ORB_SHADER_CODE
	_gem_orb_mat = ShaderMaterial.new()
	_gem_orb_mat.shader = go_shader

	# 2. Gems layer
	_gems_mm = _make_mm_node(_build_gem_mesh(), GEM_CAPACITY, _gem_orb_mat, true, false)
	_gems_mm_res = _gems_mm.multimesh
	parent_arena.add_child(_gems_mm)

	# 3. Caller hook for chests & ground weapon pools (under entities!)
	before_entities_callback.call()

	# 4. Enemy drop shadows + Enemy archetype batches
	_shadows_mm = _make_mm_node(_build_circle_mesh(12, Color(0.0, 0.0, 0.0, 0.34)), SHADOW_CAPACITY, null, false, false)
	_shadows_mm_res = _shadows_mm.multimesh
	parent_arena.add_child(_shadows_mm)

	var kind_count: int = GameBalance.EnemyKind.size()
	_enemy_vis_counts.resize(kind_count)
	_enemy_vis_counts.fill(0)
	_enemy_rot_mode.resize(kind_count)
	_enemy_rot_mode.fill(0)
	for kind in range(kind_count):
		var mesh: ArrayMesh = _build_enemy_mesh(kind)
		var cap: int = 384 if kind in [GameBalance.EnemyKind.BAT, GameBalance.EnemyKind.ZOMBIE, GameBalance.EnemyKind.SKELETON] else DEFAULT_ENEMY_CAP
		var mmi: MultiMeshInstance2D = _make_mm_node(mesh, cap, _shared_mat, false, true)
		if kind == GameBalance.EnemyKind.GHOUL:
			mmi.self_modulate = Color(1.0, 1.0, 1.0, 0.84)
		parent_arena.add_child(mmi)
		_enemy_mms.append(mmi)
		_enemy_mm_res.append(mmi.multimesh)
		match kind:
			GameBalance.EnemyKind.BAT, GameBalance.EnemyKind.ELDER_BAT, GameBalance.EnemyKind.SKELETON, GameBalance.EnemyKind.WEREWOLF, GameBalance.EnemyKind.HELLHOUND, GameBalance.EnemyKind.BLOOD_ACOLYTE:
				_enemy_rot_mode[kind] = 1
			GameBalance.EnemyKind.MUDMAN, GameBalance.EnemyKind.IRON_MUMMY:
				_enemy_rot_mode[kind] = 2
			GameBalance.EnemyKind.BRIAR_SENTINEL:
				_enemy_rot_mode[kind] = 3
			GameBalance.EnemyKind.BOSS_ELITE, GameBalance.EnemyKind.DREAD_SOVEREIGN, GameBalance.EnemyKind.REAPER:
				_enemy_rot_mode[kind] = 4

	# 5. Telegraph & Boss HP overlay
	_overlay_node = Node2D.new()
	_overlay_node.z_index = 18
	_overlay_node.draw.connect(_draw_telegraphs_and_boss_bars)
	parent_arena.add_child(_overlay_node)


func build_top_batches(parent_arena: Node2D) -> void:
	# Particles above weapon clutter; Enemy orbs above particles & floating damage text!
	_particles_mm = _make_mm_node(_build_circle_mesh(8, Color.WHITE), PARTICLE_CAPACITY, null, true, false)
	_particles_mm_res = _particles_mm.multimesh
	parent_arena.add_child(_particles_mm)

	_orbs_mm = _make_mm_node(_build_orb_mesh(), ORB_CAPACITY, _gem_orb_mat, true, false)
	_orbs_mm_res = _orbs_mm.multimesh
	_orbs_mm.z_index = 22
	parent_arena.add_child(_orbs_mm)


func _make_mm_node(mesh: ArrayMesh, cap: int, mat: Material, use_cols: bool, use_custom: bool) -> MultiMeshInstance2D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = use_cols
	mm.use_custom_data = use_custom
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	if mat != null:
		node.material = mat
	return node


func update_batches(
	cam_pos: Vector2,
	vp_size: Vector2,
	enemies: Array,
	gems: Array,
	orbs: Array,
	particles: Array
) -> void:
	_cam_center = cam_pos
	_half_vp = vp_size * 0.5 + Vector2(96.0, 96.0)
	var quad_sz: Vector2 = vp_size + Vector2(260.0, 260.0)

	_bg_quad.position = cam_pos
	if _bg_quad.scale != quad_sz:
		_bg_quad.scale = quad_sz

	var min_x: float = cam_pos.x - _half_vp.x
	var max_x: float = cam_pos.x + _half_vp.x
	var min_y: float = cam_pos.y - _half_vp.y
	var max_y: float = cam_pos.y + _half_vp.y

	# 1. XP Gems
	var gem_mm: MultiMesh = _gems_mm_res
	var g_vis: int = 0
	for g_var in gems:
		var g: GemScript = g_var as GemScript
		var gp: Vector2 = g.position
		if gp.x < min_x or gp.x > max_x or gp.y < min_y or gp.y > max_y:
			continue
		if g_vis >= gem_mm.instance_count:
			_grow_multimesh(gem_mm, gem_mm.instance_count * 2)
		var bob: float = 0.0 if g.magnetized else sin(g._phase) * 1.6
		var g_col: Color = _GEM_COL_BLUE
		var sz: float = 5.2
		if g.xp_value >= 10 or g.is_consolidated:
			g_col = _GEM_COL_RED
			sz = 8.4 if g.is_consolidated else 7.6
		elif g.xp_value >= 2:
			g_col = _GEM_COL_GREEN
			sz = 6.4
		gem_mm.set_instance_transform_2d(g_vis, Transform2D(Vector2(sz, 0.0), Vector2(0.0, sz), Vector2(gp.x, gp.y + bob)))
		gem_mm.set_instance_color(g_vis, g_col)
		g_vis += 1
	gem_mm.visible_instance_count = g_vis

	# 2. Shadows + Enemies
	_enemies_ref = enemies
	_enemy_vis_counts.fill(0)
	var shadow_mm: MultiMesh = _shadows_mm_res
	var s_vis: int = 0
	var need_overlay: bool = false
	var mm_max_idx: int = _enemy_mm_res.size() - 1

	for e_var in enemies:
		var e: EnemyScript = e_var as EnemyScript
		if not e.alive:
			continue
		var ep: Vector2 = e.position
		var er: float = e.radius
		if ep.x < min_x - er or ep.x > max_x + er or ep.y < min_y - er or ep.y > max_y + er:
			continue

		var kind: int = clampi(e.kind, 0, mm_max_idx)
		if not need_overlay and (kind == GameBalance.EnemyKind.BLOOD_ACOLYTE or kind >= GameBalance.EnemyKind.BOSS_ELITE):
			if e.is_boss or e.has_active_telegraph():
				need_overlay = true

		# Shadow
		if s_vis >= shadow_mm.instance_count:
			_grow_multimesh(shadow_mm, shadow_mm.instance_count * 2)
		var sr: float = er * 0.85
		shadow_mm.set_instance_transform_2d(s_vis, Transform2D(Vector2(sr, 0.0), Vector2(0.0, sr), Vector2(ep.x, ep.y + er * 0.38)))
		s_vis += 1

		# Enemy body
		var e_mm: MultiMesh = _enemy_mm_res[kind]
		var idx: int = _enemy_vis_counts[kind]
		if idx >= e_mm.instance_count:
			_grow_multimesh(e_mm, e_mm.instance_count * 2)
		var scl: float = er * (1.0 + sin(e.anim_phase) * 0.035)
		var rmode: int = _enemy_rot_mode[kind]
		if rmode == 0:
			e_mm.set_instance_transform_2d(idx, Transform2D(Vector2(scl, 0.0), Vector2(0.0, scl), ep))
		else:
			var rot: float = e.facing_angle if rmode == 1 else (e.facing_angle * 0.15 if rmode == 2 else (e.anim_phase * 0.25 if rmode == 3 else e.anim_phase * 0.16))
			var cr: float = cos(rot) * scl
			var sr_v: float = sin(rot) * scl
			e_mm.set_instance_transform_2d(idx, Transform2D(Vector2(cr, sr_v), Vector2(-sr_v, cr), ep))
		e_mm.set_instance_custom_data(idx, _FLASH_ON if e.hit_flash_timer > 0.0 else _FLASH_OFF)
		_enemy_vis_counts[kind] = idx + 1

	shadow_mm.visible_instance_count = s_vis
	for k in range(_enemy_mm_res.size()):
		_enemy_mm_res[k].visible_instance_count = _enemy_vis_counts[k]

	_overlay_node.visible = need_overlay
	if need_overlay:
		_overlay_node.queue_redraw()

	# 3. Enemy Orbs (high-contrast dark-rimmed directional bolts above visual clutter)
	var orb_mm: MultiMesh = _orbs_mm_res
	var o_vis: int = 0
	for o_var in orbs:
		var o: OrbScript = o_var as OrbScript
		var op: Vector2 = o.position
		if op.x < min_x - 24.0 or op.x > max_x + 24.0 or op.y < min_y - 24.0 or op.y > max_y + 24.0:
			continue
		if o_vis >= orb_mm.instance_count:
			_grow_multimesh(orb_mm, orb_mm.instance_count * 2)
		var pulse_wave: float = 0.5 + 0.5 * sin(o.lifetime * 20.0)
		var o_rad: float = o.radius * (1.12 + pulse_wave * 0.16)
		var o_rot: float = o.velocity.angle()
		var ocol: Color = _ORB_BOSS_COL if o.is_boss_orb else _ORB_REG_COL
		var co: float = cos(o_rot) * o_rad
		var so: float = sin(o_rot) * o_rad
		orb_mm.set_instance_transform_2d(o_vis, Transform2D(Vector2(co, so), Vector2(-so, co), op))
		orb_mm.set_instance_color(o_vis, ocol)
		o_vis += 1
	orb_mm.visible_instance_count = o_vis

	# 4. Burst Particles
	var pt_mm: MultiMesh = _particles_mm_res
	var p_vis: int = 0
	for pt_var in particles:
		var pt: BurstParticle = pt_var as BurstParticle
		var pp: Vector2 = pt.pos
		if pp.x < min_x or pp.x > max_x or pp.y < min_y or pp.y > max_y:
			continue
		if p_vis >= pt_mm.instance_count:
			_grow_multimesh(pt_mm, pt_mm.instance_count * 2)
		var alpha: float = clampf(pt.life / maxf(0.001, pt.max_life), 0.0, 1.0)
		var rad: float = pt.radius * alpha + 0.6
		var c: Color = pt.color
		pt_mm.set_instance_transform_2d(p_vis, Transform2D(Vector2(rad, 0.0), Vector2(0.0, rad), pp))
		pt_mm.set_instance_color(p_vis, Color(c.r, c.g, c.b, alpha))
		p_vis += 1
	pt_mm.visible_instance_count = p_vis


func _grow_multimesh(mm: MultiMesh, new_cap: int) -> void:
	var old_cap: int = mm.instance_count
	var has_cols: bool = mm.use_colors
	var has_custom: bool = mm.use_custom_data
	var saved_xforms: Array[Transform2D] = []
	var saved_cols: Array[Color] = []
	var saved_customs: Array[Color] = []
	saved_xforms.resize(old_cap)
	if has_cols:
		saved_cols.resize(old_cap)
	if has_custom:
		saved_customs.resize(old_cap)
	for i in range(old_cap):
		saved_xforms[i] = mm.get_instance_transform_2d(i)
		if has_cols:
			saved_cols[i] = mm.get_instance_color(i)
		if has_custom:
			saved_customs[i] = mm.get_instance_custom_data(i)
	mm.instance_count = new_cap
	for i in range(old_cap):
		mm.set_instance_transform_2d(i, saved_xforms[i])
		if has_cols:
			mm.set_instance_color(i, saved_cols[i])
		if has_custom:
			mm.set_instance_custom_data(i, saved_customs[i])


func _draw_telegraphs_and_boss_bars() -> void:
	for e_var in _enemies_ref:
		var e: EnemyScript = e_var as EnemyScript
		if not e.alive:
			continue
		if not (e.is_boss or e.has_active_telegraph()):
			continue
		var p: Vector2 = e.position
		if absf(p.x - _cam_center.x) > _half_vp.x + 120.0 or absf(p.y - _cam_center.y) > _half_vp.y + 120.0:
			continue

		if e.kind == GameBalance.EnemyKind.HELLHOUND and e._dash_telegraph > 0.0:
			_overlay_node.draw_arc(p, e.radius * 1.45, 0.0, TAU, 22, Color(1.0, 0.65, 0.20, 0.85), 2.2)
			_overlay_node.draw_line(p, p + e._dash_dir * 48.0, Color(1.0, 0.65, 0.20, 0.55), 2.0)
		elif e.kind == GameBalance.EnemyKind.BLOOD_ACOLYTE and e._cast_telegraph > 0.0:
			var charge_p: float = 1.0 - clampf(e._cast_telegraph / 0.65, 0.0, 1.0)
			var cdir: Vector2 = e._cast_dir
			var muzzle: Vector2 = p + cdir * (e.radius + 6.0)
			_overlay_node.draw_dashed_line(muzzle, muzzle + cdir * 165.0, Color(1.0, 0.48, 0.16, 0.26 + 0.34 * charge_p), 1.6, 8.0)
			_overlay_node.draw_arc(p, e.radius * (1.65 - 0.25 * charge_p), 0.0, TAU, 24, Color(1.0, 0.24, 0.52, 0.72 + 0.24 * charge_p), 2.4)
			_overlay_node.draw_circle(muzzle, 3.0 + 4.5 * charge_p, Color(1.0, 0.56, 0.14, 0.85))
			_overlay_node.draw_circle(muzzle, 1.5 + 2.0 * charge_p, Color(1.0, 0.96, 0.86, 0.95))
		elif e.kind == GameBalance.EnemyKind.DREAD_SOVEREIGN:
			var aura_col := Color(1.0, 0.80, 0.24, 0.45 if e._boss_phase2 else 0.28)
			_overlay_node.draw_arc(p, e.radius * 1.32, 0.0, TAU, 40, aura_col, 2.4)
			if e._boss_charge_telegraph > 0.0:
				_overlay_node.draw_line(p, p + e._boss_charge_dir * 380.0, Color(1.0, 0.36, 0.24, 0.72), 4.0)
			if e._boss_slam_telegraph > 0.0:
				var prog: float = 1.0 - (e._boss_slam_telegraph / 0.95)
				_overlay_node.draw_arc(p, e._boss_slam_radius, 0.0, TAU, 40, Color(1.0, 0.76, 0.24, 0.88), 3.0)
				_overlay_node.draw_circle(p, e._boss_slam_radius * prog, Color(1.0, 0.34, 0.24, 0.20))
		elif e.kind == GameBalance.EnemyKind.BOSS_ELITE:
			_overlay_node.draw_arc(p, e.radius * 1.32, 0.0, TAU, 36, Color(1.0, 0.80, 0.24, 0.30), 2.2)
			var bw: float = 56.0
			var bh: float = 5.5
			var bpos := p + Vector2(-bw * 0.5, -e.radius * 1.25 - 12.0)
			var ratio: float = clampf(e.hp / maxf(1.0, e.max_hp), 0.0, 1.0)
			_overlay_node.draw_rect(Rect2(bpos - Vector2(1.0, 1.0), Vector2(bw + 2.0, bh + 2.0)), Color(0.05, 0.05, 0.08, 0.92))
			_overlay_node.draw_rect(Rect2(bpos, Vector2(bw, bh)), Color(0.22, 0.06, 0.10))
			_overlay_node.draw_rect(Rect2(bpos, Vector2(bw * ratio, bh)), Color(1.0, 0.80, 0.24))


# --- Static ArrayMesh Procedural Vector Builders (Zero-Texture Crisp Geometry) ---

func _finalize_mesh(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _append_fan(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, ring: PackedVector2Array, center: Vector2, col: Color, uv_x: float = 0.0) -> void:
	var n: int = ring.size()
	var uv := Vector2(uv_x, 0.0)
	for i in range(n):
		var j: int = (i + 1) % n
		verts.append(center)
		verts.append(ring[i])
		verts.append(ring[j])
		cols.append(col)
		cols.append(col)
		cols.append(col)
		uvs.append(uv)
		uvs.append(uv)
		uvs.append(uv)


func _append_disc(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, center: Vector2, r: float, segs: int, col: Color, uv_x: float = 0.0) -> void:
	var ring := PackedVector2Array()
	ring.resize(segs)
	for i in range(segs):
		ring[i] = center + Vector2.from_angle(TAU * float(i) / float(segs)) * r
	_append_fan(verts, cols, uvs, ring, center, col, uv_x)


func _append_outline_band(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, ring: PackedVector2Array, scale_out: float, col: Color) -> void:
	var n: int = ring.size()
	var uv := Vector2.ZERO
	for i in range(n):
		var j: int = (i + 1) % n
		var p0: Vector2 = ring[i]
		var p1: Vector2 = ring[j]
		var q0: Vector2 = p0 * scale_out
		var q1: Vector2 = p1 * scale_out
		verts.append(p0)
		verts.append(q0)
		verts.append(q1)
		verts.append(p0)
		verts.append(q1)
		verts.append(p1)
		for _k in range(6):
			cols.append(col)
			uvs.append(uv)


func _append_line_quad(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, a: Vector2, b: Vector2, half_w: float, col: Color) -> void:
	var dir: Vector2 = (b - a).normalized()
	var perp := Vector2(-dir.y, dir.x) * half_w
	var uv := Vector2.ZERO
	verts.append(a + perp)
	verts.append(b + perp)
	verts.append(b - perp)
	verts.append(a + perp)
	verts.append(b - perp)
	verts.append(a - perp)
	for _k in range(6):
		cols.append(col)
		uvs.append(uv)


func _build_bg_quad_mesh() -> ArrayMesh:
	var verts := PackedVector2Array([
		Vector2(-0.5, -0.5),
		Vector2(0.5, -0.5),
		Vector2(0.5, 0.5),
		Vector2(-0.5, -0.5),
		Vector2(0.5, 0.5),
		Vector2(-0.5, 0.5),
	])
	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0),
	])
	var cols := PackedColorArray([
		Color.WHITE, Color.WHITE, Color.WHITE,
		Color.WHITE, Color.WHITE, Color.WHITE,
	])
	return _finalize_mesh(verts, cols, uvs)


func _build_circle_mesh(segs: int, col: Color) -> ArrayMesh:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	_append_disc(verts, cols, uvs, Vector2.ZERO, 1.0, segs, col)
	return _finalize_mesh(verts, cols, uvs)


func _build_gem_mesh() -> ArrayMesh:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	# Soft outer aura (0.18 alpha tinted by instance_color)
	_append_disc(verts, cols, uvs, Vector2.ZERO, 1.38, 10, Color(1.0, 1.0, 1.0, 0.18), 0.0)
	var diamond := PackedVector2Array([
		Vector2(0.0, -1.0),
		Vector2(0.72, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-0.72, 0.0),
	])
	_append_fan(verts, cols, uvs, diamond, Vector2.ZERO, Color.WHITE, 0.0)
	_append_disc(verts, cols, uvs, Vector2(0.0, -0.22), 0.22, 8, Color.WHITE, 1.0)
	return _finalize_mesh(verts, cols, uvs)


func _build_orb_mesh() -> ArrayMesh:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	# 1. Soft electric magenta-crimson outer hazard halo (draws crisp danger silhouette over fire/gold FX)
	_append_disc(verts, cols, uvs, Vector2.ZERO, 2.05, 16, Color(1.0, 1.0, 1.0, 0.46), 0.5)
	# 2. Directional ember wake pointing backward (-X)
	var wake := PackedVector2Array([
		Vector2(0.25, -0.90),
		Vector2(-2.60, 0.0),
		Vector2(0.25, 0.90),
	])
	_append_fan(verts, cols, uvs, wake, Vector2(-0.35, 0.0), Color(1.0, 1.0, 1.0, 0.74), 0.5)
	# 3. Thick obsidian dark contrast rim (never washed out by bright weapon halos)
	var body_pts := PackedVector2Array([
		Vector2(1.42, 0.0),
		Vector2(0.32, 0.98),
		Vector2(-0.98, 0.68),
		Vector2(-1.28, 0.0),
		Vector2(-0.98, -0.68),
		Vector2(0.32, -0.98),
	])
	_append_outline_band(verts, cols, uvs, body_pts, 1.38, Color(0.03, 0.01, 0.02, 0.98))
	_append_fan(verts, cols, uvs, body_pts, Vector2.ZERO, Color(0.03, 0.01, 0.02, 0.98), 0.0)
	# 4. Blazing orange-amber inner bolt (tinted cleanly by per-instance color)
	var inner_pts := PackedVector2Array()
	inner_pts.resize(body_pts.size())
	for i in range(body_pts.size()):
		inner_pts[i] = body_pts[i] * 0.90
	_append_fan(verts, cols, uvs, inner_pts, Vector2.ZERO, Color.WHITE, 0.0)
	# 5. Incandescent white-gold hot core
	_append_disc(verts, cols, uvs, Vector2(0.20, 0.0), 0.54, 12, Color.WHITE, 1.0)
	return _finalize_mesh(verts, cols, uvs)


func _regular_poly(sides: int, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(sides)
	for i in range(sides):
		pts[i] = Vector2.from_angle(TAU * float(i) / float(sides)) * r
	return pts


func _star_poly(points: int, outer_r: float, inner_r: float) -> PackedVector2Array:
	var total: int = points * 2
	var pts := PackedVector2Array()
	pts.resize(total)
	for i in range(total):
		var rad: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = Vector2.from_angle(TAU * float(i) / float(total)) * rad
	return pts


func _build_enemy_mesh(kind: int) -> ArrayMesh:
	var arch: GameBalance.EnemyArchetype = GameBalance.get_archetype(kind)
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var fill: Color = arch.color
	var accent: Color = arch.accent_color
	var border: Color = arch.border_color

	match kind:
		GameBalance.EnemyKind.BAT, GameBalance.EnemyKind.ELDER_BAT:
			var pts := PackedVector2Array([
				Vector2(1.25, 0.0),
				Vector2(-0.65, 1.15),
				Vector2(-0.30, 0.0),
				Vector2(-0.65, -1.15),
			])
			_append_outline_band(verts, cols, uvs, pts, 1.16, border)
			_append_fan(verts, cols, uvs, pts, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2(0.20, 0.0), 0.22, 8, accent)

		GameBalance.EnemyKind.ZOMBIE:
			var pts := PackedVector2Array([
				Vector2(-0.85, -0.95),
				Vector2(0.85, -0.95),
				Vector2(0.85, 0.95),
				Vector2(-0.85, 0.95),
			])
			_append_outline_band(verts, cols, uvs, pts, 1.16, border)
			_append_fan(verts, cols, uvs, pts, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2(-0.25, -0.20), 0.16, 8, accent)
			_append_disc(verts, cols, uvs, Vector2(0.25, -0.20), 0.16, 8, accent)

		GameBalance.EnemyKind.SKELETON:
			var pts := _regular_poly(5, 1.0)
			_append_outline_band(verts, cols, uvs, pts, 1.16, border)
			_append_fan(verts, cols, uvs, pts, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2.ZERO, 0.32, 10, accent)

		GameBalance.EnemyKind.GHOUL:
			var pts := PackedVector2Array([
				Vector2(0.0, -1.15),
				Vector2(0.95, 0.15),
				Vector2(0.55, 1.05),
				Vector2(0.0, 0.65),
				Vector2(-0.55, 1.05),
				Vector2(-0.95, 0.15),
			])
			_append_outline_band(verts, cols, uvs, pts, 1.15, border)
			_append_fan(verts, cols, uvs, pts, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2(0.0, -0.22), 0.24, 10, accent)

		GameBalance.EnemyKind.MUDMAN, GameBalance.EnemyKind.IRON_MUMMY:
			var sides: int = 6 if kind == GameBalance.EnemyKind.MUDMAN else 8
			var outer := _regular_poly(sides, 1.0)
			var inner := _regular_poly(sides, 0.66)
			_append_outline_band(verts, cols, uvs, outer, 1.13, Color(0.08, 0.05, 0.08))
			_append_fan(verts, cols, uvs, outer, Vector2.ZERO, border)
			_append_fan(verts, cols, uvs, inner, Vector2.ZERO, fill)
			for i in range(sides):
				_append_line_quad(verts, cols, uvs, inner[i], outer[i], 0.045, Color(0.10, 0.06, 0.10, 0.72))
			_append_disc(verts, cols, uvs, Vector2.ZERO, 0.26, 10, accent)

		GameBalance.EnemyKind.BRIAR_SENTINEL:
			var star := _star_poly(6, 1.10, 0.58)
			_append_outline_band(verts, cols, uvs, star, 1.15, border)
			_append_fan(verts, cols, uvs, star, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2.ZERO, 0.26, 10, accent)

		GameBalance.EnemyKind.BLOOD_ACOLYTE:
			# Distinct plum-magenta horned caster silhouette with bright glowing amber focus sigil
			var robe := PackedVector2Array([
				Vector2(1.30, 0.0),
				Vector2(0.28, 1.12),
				Vector2(-0.88, 0.92),
				Vector2(-0.48, 0.0),
				Vector2(-0.88, -0.92),
				Vector2(0.28, -1.12),
			])
			_append_outline_band(verts, cols, uvs, robe, 1.18, border)
			_append_fan(verts, cols, uvs, robe, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2(0.22, 0.0), 0.42, 10, Color(0.18, 0.04, 0.14))
			_append_disc(verts, cols, uvs, Vector2(0.26, 0.0), 0.28, 10, accent)

		GameBalance.EnemyKind.WEREWOLF, GameBalance.EnemyKind.HELLHOUND:
			var pts := PackedVector2Array([
				Vector2(1.42, 0.0),
				Vector2(-0.90, 1.02),
				Vector2(-0.35, 0.0),
				Vector2(-0.90, -1.02),
			])
			_append_outline_band(verts, cols, uvs, pts, 1.14, border)
			_append_fan(verts, cols, uvs, pts, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2(0.22, 0.0), 0.28, 10, accent)

		GameBalance.EnemyKind.BOSS_ELITE, GameBalance.EnemyKind.DREAD_SOVEREIGN, GameBalance.EnemyKind.REAPER:
			var pts_n: int = 10 if kind == GameBalance.EnemyKind.DREAD_SOVEREIGN else 8
			var star := _star_poly(pts_n, 1.14, 0.74)
			_append_outline_band(verts, cols, uvs, star, 1.11, border)
			_append_fan(verts, cols, uvs, star, Vector2.ZERO, fill)
			_append_disc(verts, cols, uvs, Vector2.ZERO, 0.42, 14, Color(0.14, 0.04, 0.08))
			_append_disc(verts, cols, uvs, Vector2.ZERO, 0.28, 12, accent)

	return _finalize_mesh(verts, cols, uvs)
