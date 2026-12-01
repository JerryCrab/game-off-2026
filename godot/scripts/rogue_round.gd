extends "res://scripts/round.gd"
## 肉鸽房间测试：按房间数据摆放掩体、颜料桶和武器，按波次刷怪。
## 一局按 RogueRooms.RUN 的路线连续推进：清空房间后走进出口进入下一个房间，状态继承。
## 进入存档点房间时存档；阵亡后按 R 回到最近的存档点，按默认状态重来，阵亡时手上的特殊武器留在原地。
## 武器栏：开局小刀和手枪，捡到的常驻武器一直持有（随强化一起存档），数字键或 Tab 切换。
## 敌人不掉武器，改掉能力：普通怪按概率掉普通能力，精英和 Boss 另掉稀有能力，走过去自动拾取。

const RogueRooms := preload("res://scripts/rogue_rooms.gd")
const EndlessRooms := preload("res://scripts/endless_rooms.gd")
const EndlessDifficulty := preload("res://scripts/endless_difficulty.gd")
const RoguePauseMenu := preload("res://scripts/rogue_pause_menu.gd")
const AbilityChoice := preload("res://scripts/rare_ability_choice.gd")
const RogueMenu := preload("res://scripts/rogue_menu.gd")
const RogueSettings := preload("res://scripts/rogue_settings.gd")
const RogueSettingsMenu := preload("res://scripts/rogue_settings_menu.gd")
const ROOM_WEAPONS := {
	"knife": preload("res://resources/weapons/knife.tres"),
	"sword": preload("res://resources/weapons/sword.tres"),
	"pistol": preload("res://resources/weapons/pistol.tres"),
	"automatic": preload("res://resources/weapons/automatic.tres"),
	"shotgun": preload("res://resources/weapons/shotgun.tres"),
	"rainbow": preload("res://resources/weapons/rainbow.tres"),
}
## 每波送的新武器出现时，提示它适合怎么用。
const WEAPON_TIPS := {
	"pistol": "射程比枪手远，站在掩体后一个个点掉",
	"shotgun": "贴近一枪喷倒一群，打成群的色虫最爽",
	"automatic": "按住连射，专打血厚的单个目标，打散开的群就浪费",
	"sword": "按住左键旋转：打退周围的怪、弹开子弹，转太久会晕",
}
## 走到暗门多近时显出它（px）。
const BRANCH_REVEAL_DISTANCE := 160.0
const HUES := {
	"W": ShooterColor.Hue.WHITE, "R": ShooterColor.Hue.RED, "G": ShooterColor.Hue.GREEN,
	"B": ShooterColor.Hue.BLUE, "K": ShooterColor.Hue.BLACK,
}
const BOSS_CONFIG_IDS := {
	RogueRooms.Encounter.TRIANGLE: "triangle",
	RogueRooms.Encounter.RING: "tide",
	RogueRooms.Encounter.VINE: "vine",
	RogueRooms.Encounter.CORE: "core",
}
const CORE_SUMMON_TYPES := ["M02", "M04"]
const CORE_SUMMON_LIMIT := 4
const SHIFT_HINT_RANGE := 420.0
## 战斗画面铺满屏幕（v0.6.48）。摄像机跟随玩家，但始终能看全整个房间：
## 房间外再留 CAMERA_MAP_MARGIN 一圈，摄像机中心只在「这一圈仍完整留在画面里」的范围内移动。
## CAMERA_ZOOM 越大地图越大、跟随的余量越小；大到放不下整张地图时自动缩回能放下的倍数。
const BATTLE_SIZE := ShooterRogueHUD.DESIGN_SIZE
const CAMERA_ZOOM := 1.1
const CAMERA_MAP_MARGIN := 36.0
const CAMERA_SMOOTHING := 6.0

static var room_index := 0
static var endless_stage := 0
static var endless_seed := 0
static var endless_rooms: Array[Dictionary] = []
static var end_screen_frame: ImageTexture
static var shift_hint_enabled := true
static var god_mode := false
## 跨房间继承玩家状态（生命、颜料、武器、当前颜色）。
static var carry_enabled := true
## 下一次载入房间时怎样设置玩家：fresh 按房间设定开局，carry 继承上一房间，restart 回到进入本房间时的状态。
static var next_load := "fresh"
static var carried_state: Dictionary = {}
static var entry_state: Dictionary = {}
## 一局的路线（每一步的房间下标）、走到第几步、是否在岔路房间里。
static var run_rooms: Array[int] = []
static var run_step := 0
static var in_branch := false
static var branch_completed := false
## 没打武器大师就从宝库（4.5）出去时为 true：下一次载入回到进来的那一关，按已清房处理（v0.6.47）。
static var returning_from_branch := false
## 最近的存档点：路线第几步、是否在岔路房间。
static var checkpoint_step := 0
static var checkpoint_branch := false
static var rolled_mid_boss := RogueRooms.Encounter.TRIANGLE
static var mid_boss_override := RogueRooms.Encounter.NORMAL
## 阵亡时留在房间里的武器：房间 id → [{kind, pos, rainbow_ammo}]。捡走后移除。
static var lost_weapons: Dictionary = {}
## 下一个房间开场时显示的提示。
static var notice := ""
static var run_upgrades: Dictionary = {}
static var claimed_upgrade_rooms: Dictionary = {}
static var checkpoint_upgrades: Dictionary = {}
## 本局解锁的常驻武器（ShooterWeapon.Kind 列表，按获得顺序）。为空时用开局武器。
static var run_weapons: Array = []
const START_WEAPONS: Array[ShooterWeapon.Kind] = [ShooterWeapon.Kind.KNIFE, ShooterWeapon.Kind.PISTOL]
## 常规武器（策划定的）：第 3 关 Boss 之前全部解锁。第 2 关三波依次送剑、散弹、自动枪，没捡的清房时自动放进武器栏；
## 从 Esc 直接跳到第 3 关及以后时也补齐。
const REGULAR_WEAPONS: Array[ShooterWeapon.Kind] = [ShooterWeapon.Kind.KNIFE, ShooterWeapon.Kind.PISTOL,
	ShooterWeapon.Kind.SWORD, ShooterWeapon.Kind.SHOTGUN, ShooterWeapon.Kind.AUTOMATIC]
## 第一次进入时加载团队默认配置（godot/config/rogue_default.json）。
static var defaults_loaded := false

const DEFAULT_UPGRADE_POOL: Array[ShooterUpgrade] = [
	preload("res://resources/upgrades/attack.tres"),
	preload("res://resources/upgrades/attack_rate.tres"),
	preload("res://resources/upgrades/counter.tres"),
	preload("res://resources/upgrades/max_health.tres"),
	preload("res://resources/upgrades/armor.tres"),
	preload("res://resources/upgrades/move_speed.tres"),
	preload("res://resources/upgrades/pigment_cost.tres"),
	preload("res://resources/upgrades/refund.tres"),
	preload("res://resources/upgrades/knockback.tres"),
	preload("res://resources/upgrades/magnet.tres"),
]
const DEFAULT_RARE_POOL: Array[ShooterUpgrade] = [
	preload("res://resources/upgrades/rare_clone.tres"),
	preload("res://resources/upgrades/rare_shockwave.tres"),
	preload("res://resources/upgrades/rare_chain.tres"),
	preload("res://resources/upgrades/rare_burst.tres"),
	preload("res://resources/upgrades/rare_lifesteal.tres"),
	preload("res://resources/upgrades/rare_perfect.tres"),
	preload("res://resources/upgrades/rare_sword_wave.tres"),
	preload("res://resources/upgrades/rare_endless_spin.tres"),
	preload("res://resources/upgrades/rare_knife.tres"),
	preload("res://resources/upgrades/rare_regen.tres"),
	preload("res://resources/upgrades/rare_revive.tres"),
]
## 普通能力池（v0.6.27，策划在能力池表里定的）：普通怪按概率掉、清房二选一、Esc 测试按钮共用。
@export var upgrade_pool: Array[ShooterUpgrade] = DEFAULT_UPGRADE_POOL.duplicate()
## 稀有能力池：符合掉率的精英和 Boss 倒下后打开选择窗口。持有上限已满的能力不再入选。
@export var rare_pool: Array[ShooterUpgrade] = DEFAULT_RARE_POOL.duplicate()
const CHAIN_RADIUS := 100.0
const CHAIN_DAMAGE := 15.0
const CHAIN_DELAY := 0.12
const BURST_SCALE := 0.3
enum RewardKind { RARE, ROOM_CLEAR }

var _pending_choices: Array[RewardKind] = []
var _ability_choice: AbilityChoice
var _choice_options: Array[ShooterUpgrade] = []
var _choice_paused := false
var _clone: ShooterPlayerClone
var _ability_drops: Array[ShooterUpgradePickup] = []

var _entry_upgrades: Dictionary
var _room: Dictionary
var _rules: Dictionary
var _wave := 0
var _endless_planned_wave := 0
var _active_wave := -1
var _max_wave := 0
var _waves: Dictionary = {}
var _pending: Array = []
var _cleared := false
var _exit_needs_reentry := false
var _victory_continued := false
var _victory_overlay: Control
var _gate_shown := -1
var _buckets_released: Dictionary = {}
var _rogue_arena: RogueArena
var _wave_timer: Timer
var _menu: RogueMenu
var _settings_menu: RogueSettingsMenu
var _rogue_pause_menu: RoguePauseMenu
var _test_tools_enabled := false
var _rogue_hud: ShooterRogueHUD
var _room_description: String
var _clear_weapons: Array[String] = []
var _clear_weapon_dropped := false
var _battle_viewport: SubViewport
var _camera: Camera2D
var _status: Label
var _banner: Label
var _tutorial: Label
var _shift_label: Label
var _wrong_color_time := 0.0
var _banner_tween: Tween
var _notice: Label
var _ability_notice := ""
var _refund_carry: Dictionary = {}
var _offered_pickups: Array[ShooterWeaponPickup] = []
var _ability_notice_frame := -1
var _notice_tween: Tween
var _lost_pickups: Array = []
var _leaving := false
var _boss: ShooterRogueBoss
var _boss_shed_count := 0
var _summon_pending := false
var _summon_delay := -1.0
var _last_kill_at := Vector2.ZERO


func _ready() -> void:
	GameText.translate_tree(self)
	get_window().content_scale_size = ShooterRogueHUD.DESIGN_SIZE
	_build_battle_viewport()
	_player.external_pointer = true
	_player.color_wheel_parent = $HUD
	get_window().size_changed.connect(_on_viewport_resize)
	pigment_experiment = true
	room_index = clampi(room_index, 0, RogueRooms.ROOMS.size() - 1)
	if run_rooms.is_empty():
		_new_run()
		_place_in_run(room_index)
	_room = endless_rooms[run_step] if endless_stage > 0 else RogueRooms.ROOMS[room_index]
	_rules = RogueSettings.room_rules(str(_room.get("base_room_id", _room["id"]))).duplicate()
	if endless_stage > 0:
		_rules["checkpoint"] = false
		_rules["next_wave"] = 0
	var new_checkpoint := false
	var is_checkpoint := bool(_rules.get("checkpoint", false))
	if is_checkpoint:
		new_checkpoint = checkpoint_step != run_step or checkpoint_branch != in_branch
		checkpoint_step = run_step
		checkpoint_branch = in_branch

	_rogue_arena = _arena as RogueArena
	_rogue_arena.build_room(_room["cover"], [], _room.get("branch", false),
		_room.get("branch_hidden", false))
	_rogue_arena.exit_open = _room.get("exit_open", false)
	_spawn_timer.stop()
	_enemy_skill_effects = ShooterEnemySkillEffects.new()
	_enemy_skill_effects.name = "EnemySkillEffects"
	_world.add_child(_enemy_skill_effects)
	_rogue_arena.set_lighting_enabled(true)
	var lighting := ShooterBattleLighting.new()
	lighting.name = "BattleLighting"
	_world.add_child(lighting)
	_wave_timer = Timer.new()
	_wave_timer.one_shot = true
	_wave_timer.timeout.connect(_spawn_pending_wave)
	_world.add_child(_wave_timer)

	_player.tuning = _tuning
	_player.arena = _arena
	_player.position = RogueArena.tile_to_px(2.0, 8.0)
	_player.pigment_experiment = true
	_player.process_physics_priority = -10
	_player.apply_experiment_settings(_experiment_settings, true)
	_player.weapon_inventory = true
	_apply_weapon_progress()
	## 能力先恢复：生命上限等数值要在套用进房 / 继承状态之前算好。稀有能力和普通能力使用各自的奖励池，恢复时载入两类资源。
	var catalog: Array[ShooterUpgrade] = upgrade_pool.duplicate()
	catalog.append_array(rare_pool)
	_player.player_state.upgrades.restore(run_upgrades, catalog)
	_player.refresh_upgrade_stats(false)
	_player.health = _player.max_health
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var key: String = ["pigment_r", "pigment_g", "pigment_b"][hue - ShooterColor.Hue.RED]
		_player._set_pigment(hue, minf(float(_rules[key]), _player.pigment_limit(hue)))
	var carried := false
	if (carry_enabled or endless_stage > 0) and next_load == "carry" and not carried_state.is_empty():
		_apply_player_state(carried_state)
		carried = true
	elif (carry_enabled or endless_stage > 0) and next_load == "restart" and entry_state.get("room", "") == _room["id"]:
		_apply_player_state(entry_state)
	next_load = "restart"
	var floored := _apply_pigment_floor()
	var boss_healed := _apply_boss_entry_heal()
	entry_state = _capture_player_state()
	_entry_upgrades = _capture_upgrade_progress()
	if is_checkpoint:
		checkpoint_upgrades = _entry_upgrades
	_player.player_state.upgrades.changed.connect(_on_upgrades_changed)
	_player.health_changed.connect(_update_health)
	_player.color_changed.connect(_update_color)
	_player.died.connect(_finish)
	_player.projectile_requested.connect(_spawn_projectile)
	_setup_battle_audio()
	_player.weapon_context_changed.connect(_update_weapon_hud)
	_player.weapon_taken.connect(_on_weapon_taken)
	_player.weapon_projectile_requested.connect(_spawn_weapon_projectile)
	_player.sword_wave_requested.connect(_spawn_sword_wave)
	_player.revived.connect(func() -> void: _show_notice(GameText.t("不屈 · 你又站起来了（这项能力已用掉）")))

	_build_hud()
	if not defaults_loaded:
		defaults_loaded = true
		if _load_default_config():
			_load_room.call_deferred(room_index, "fresh")
	_apply_magnet()
	_sync_clone.call_deferred()
	if returning_from_branch:
		_return_from_branch()
		return
	_place_items()
	if _boss_encounter():
		_release_buckets(0)
		_spawn_boss(_room_encounter())
	_build_waves()
	_update_health(_player.health, _player.max_health)
	_update_color(_player.combat_color)
	_update_weapon_hud()
	_spawn_wave_now(0)
	var hints: Dictionary = _room.get("hints", {})
	var title := _room_title()
	if carried:
		title += GameText.t(" · 已继承上一房间的生命、颜料和武器")
	_show_banner(GameText.t(str(hints.get(0, title))))
	var notices: Array[String] = []
	if not notice.is_empty():
		notices.append(notice)
		notice = ""
	elif new_checkpoint and (run_step > 0 or in_branch):
		notices.append(GameText.t("到达存档点 · 之后阵亡会回到这里，按默认状态重来"))
	if boss_healed:
		notices.append(GameText.f("Boss 房：生命回到 %d", roundi(_player.health)))
	if floored:
		notices.append(GameText.f("颜料保底：不足 %d 的颜色已补到 %d", [
			roundi(RogueSettings.value("entry_floor")), roundi(RogueSettings.value("entry_floor"))]))
	if not notices.is_empty():
		_show_notice(GameText.t("　·　").join(notices))
	_update_spawn_status()


## 没打武器大师就从宝库出来，回到第 4 关：房间已经清过，不刷怪、不放补给、不再给清房奖励。
## 玩家站在上方暗门下面，出口和暗门都开着，可以去下一关，也可以再进宝库。
func _return_from_branch() -> void:
	returning_from_branch = false
	_cleared = true
	_rogue_arena.exit_open = true
	_rogue_arena.branch_revealed = true
	_rogue_arena.queue_redraw()
	_player.position = RogueArena.tile_to_px(12.0, 1.8)
	_build_waves()
	_active_wave = _max_wave
	_update_health(_player.health, _player.max_health)
	_update_color(_player.combat_color)
	_update_weapon_hud()
	_show_banner(GameText.t("回到第 4 关 · 走右边出口去下一关，或从上方暗门再进宝库"), true)
	_update_spawn_status()


func _is_tutorial() -> bool:
	return bool(_room.get("tutorial", false))


func _room_number() -> String:
	return str(run_step + 1) if endless_stage > 0 else _room["id"]


func _room_title() -> String:
	var group := GameText.f("无尽第 %d 大关", endless_stage) if endless_stage > 0 else GameText.t(_room["group"])
	return "%s  %s · %s" % [_room_number(), group, GameText.t(_room["name"])]


## 进房保底：教学房以外，三色颜料不足 entry_floor 的补到 entry_floor。返回是否补过。
func _apply_pigment_floor() -> bool:
	var floor_amount := RogueSettings.value("entry_floor")
	if floor_amount <= 0.0 or _is_tutorial():
		return false
	var raised := false
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var target := minf(floor_amount, _player.pigment_limit(hue))
		if _player.pigment_amount(hue) < target:
			_player._set_pigment(hue, target)
			raised = true
	return raised


## 进 Boss 房时把生命回到最大生命的 boss_entry_heal%（不足才回）。返回是否回过。
func _apply_boss_entry_heal() -> bool:
	var percent := RogueSettings.value("boss_entry_heal")
	if percent <= 0.0 or not _boss_encounter():
		return false
	var target := minf(float(_player.max_health), ceilf(_player.max_health * percent / 100.0))
	if _player.health >= target:
		return false
	_player.health = target
	_player.health_changed.emit(_player.health, _player.max_health)
	return true


## Boss 每掉 boss_shed_step% 最大生命，在身边掉一包克制它被打中部位颜色的颜料（附带少量回血）。
## 黑色或白色部位掉玩家最缺的颜色。一次跨过几档就掉几包。
func _boss_shed(current: float, maximum: int) -> void:
	var step := RogueSettings.value("boss_shed_step") / 100.0
	var amount := roundi(RogueSettings.value("boss_shed_amount"))
	if step <= 0.0 or amount <= 0 or maximum <= 0 or not is_instance_valid(_boss):
		return
	var crossed := floori((1.0 - current / float(maximum)) / step + 0.0001)
	while _boss_shed_count < crossed:
		_boss_shed_count += 1
		var hue := _counter_hue(_boss.damage_feedback_hue())
		var offset := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(70.0, 110.0)
		var at := (_boss.global_position + offset).clamp(RogueArena.ROOM.position + Vector2(40.0, 40.0),
			RogueArena.ROOM.end - Vector2(40.0, 40.0))
		_add_pigment_pickup(at, hue, amount, ShooterPickup.Kind.PIGMENT, roundi(RogueSettings.value("boss_shed_heal")))


func _counter_hue(target: ShooterColor.Hue) -> ShooterColor.Hue:
	if target in ShooterColor.PIGMENTS:
		for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
			if ShooterColor.relation(hue, target) == ShooterColor.Relation.ADVANTAGE:
				return hue
	var lowest: ShooterColor.Hue = ShooterColor.PIGMENTS[0]
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		if _player.pigment_amount(hue) / _player.pigment_limit(hue) < _player.pigment_amount(lowest) / _player.pigment_limit(lowest):
			lowest = hue
	return lowest


## 第一次进入肉鸽测试时，把团队默认配置读进设置菜单并应用。成功时返回 true，由调用方重载房间。
func _load_default_config() -> bool:
	if not FileAccess.file_exists(RogueSettings.DEFAULT_CONFIG):
		return false
	_settings_menu._load(_experiment_settings)
	_settings_menu._load_rogue(RogueSettings.current())
	var message := _settings_menu._load_rogue_file(RogueSettings.DEFAULT_CONFIG)
	if not message.begins_with(GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。")):
		push_warning("团队默认配置没有加载：%s" % message)
		return false
	_experiment_settings = _settings_menu.read_settings()
	RogueSettings.state = _settings_menu.read_rogue()
	return true


func _capture_player_state() -> Dictionary:
	var pigments: Array[float] = []
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		pigments.append(_player.pigment_amount(hue))
	var special: ShooterWeapon = _player.player_state.special_weapon
	return {"room": _room["id"], "health": _player.health, "pigments": pigments,
		"weapon": _player.weapon, "special": int(special.kind) if special != null else -1,
		"rainbow_ammo": _player.player_state.rainbow_ammo,
		"color": _player.combat_color}


func _apply_player_state(state: Dictionary) -> void:
	_player.health = clampf(float(state["health"]), 1.0, float(_player.max_health))
	var pigments: Array = state["pigments"]
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		_player._set_pigment(hue, minf(float(pigments[hue - ShooterColor.Hue.RED]), _player.pigment_limit(hue)))
	var special := int(state.get("special", -1))
	_player.player_state.special_weapon = ShooterExperimentSettings.WEAPONS[special] if special >= 0 else null
	_player.player_state.rainbow_ammo = int(state.get("rainbow_ammo", ShooterWeapon.RAINBOW_AMMO)) \
		if special == ShooterWeapon.Kind.RAINBOW else 0
	var weapon: ShooterWeapon = state["weapon"]
	if weapon != null and weapon in _player.weapon_slots():
		_player.weapon = weapon
	var color: ShooterColor.Hue = state["color"]
	if color == ShooterColor.Hue.WHITE or (color in ShooterColor.PIGMENTS and _player.pigment_amount(color) > 0.0):
		_player.combat_color = color


## 按本局进度摆好武器栏：常驻武器按获得顺序，没有特殊武器，手上拿第 1 格。
func _apply_weapon_progress() -> void:
	var kinds: Array = (run_weapons if not run_weapons.is_empty() else START_WEAPONS).duplicate()
	if endless_stage == 0 and room_index >= RogueRooms.index_of(RogueRooms.MID_BOSS_ROOM):
		for kind in REGULAR_WEAPONS:
			if int(kind) not in kinds:
				kinds.append(int(kind))
		run_weapons = kinds.duplicate()
	_player.player_state.weapons.clear()
	for kind in kinds:
		_player.player_state.weapons.append(ShooterExperimentSettings.WEAPONS[int(kind)])
	_player.player_state.special_weapon = null
	_player.player_state.rainbow_ammo = 0
	_player.weapon = _player.player_state.weapons[0]


func _on_weapon_taken(taken: ShooterWeapon) -> void:
	var slot := _player.weapon_slots().find(taken) + 1
	if taken.special:
		_show_notice(GameText.f("拿起特殊武器 · %s（按 %d 或 Tab 切换，阵亡时会掉在原地）", [taken.display_title(), slot]))
	else:
		var before := run_weapons.size() if not run_weapons.is_empty() else START_WEAPONS.size()
		run_weapons.clear()
		for owned in _player.player_state.weapons:
			run_weapons.append(int(owned.kind))
		if run_weapons.size() > before:
			_show_notice(GameText.f("获得武器 · %s（之后一直持有，按 %d 或 Tab 切换）", [taken.display_title(), slot]))
	_update_weapon_hud()


func _build_hud() -> void:
	$HUD/Status.hide()
	var hud := $HUD
	_rogue_hud = ShooterRogueHUD.new()
	_rogue_hud.name = "RogueHUD"
	hud.add_child(_rogue_hud)
	_status = _rogue_hud.room_label
	var nodes: Array[Dictionary] = []
	if endless_stage > 0:
		for step in endless_rooms.size():
			nodes.append({"id": str(step + 1), "type": endless_rooms[step]["type"]})
	else:
		for index in run_rooms:
			var data: Dictionary = RogueRooms.ROOMS[index]
			var kind: String = data.get("type", "tutorial" if data["tier"] == 0 else "combat")
			nodes.append({"id": data["id"], "type": kind})
	_rogue_hud.set_route(nodes, run_step, endless_stage)
	_rogue_hud.refresh_player(_player)
	_rogue_hud.refresh_upgrades(_player.player_state.upgrades)
	_room_description = EndlessRooms.pick_description(_room_encounter()) if endless_stage > 0 else str(_room.get("hud_intro", ""))
	_rogue_hud.set_room_description(GameText.t(_room_description))
	var footer := ShooterRogueHUD.make_room_footer(hud)
	_tutorial = _footer_label(footer, "RoomTutorial", ShooterRogueHUD.FOOTER_TEXT_SIZE, Color("#9fb4bd"))
	_update_tutorial_text()
	_banner = _footer_label(footer, "RoomBanner", ShooterRogueHUD.FOOTER_BANNER_SIZE, Color("#f2f5ff"))
	_notice = _footer_label(footer, "RoomNotice", ShooterRogueHUD.FOOTER_TEXT_SIZE, Color("#f2c14e"))
	_shift_label = _footer_label(footer, "ShiftHint", ShooterRogueHUD.FOOTER_TEXT_SIZE, Color("#f2c14e"))
	_shift_label.hide()
	_weapon_hint.reparent(footer, false)
	_weapon_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weapon_hint.add_theme_font_size_override("font_size", ShooterRogueHUD.FOOTER_TEXT_SIZE)
	hud.move_child($HUD/EndScreen, -1)
	_test_tools_enabled = ProjectSettings.get_setting("application/config/enable_test_tools", OS.is_debug_build()) == true
	_menu = RogueMenu.new()
	_menu.name = "RogueMenu"
	var test_pool: Array[ShooterUpgrade] = upgrade_pool.duplicate()
	test_pool.append_array(rare_pool)
	_menu.upgrade_pool = test_pool
	hud.add_child(_menu)
	_menu.room_chosen.connect(_choose_room)
	_menu.encounter_chosen.connect(_choose_encounter)
	_menu.carry_toggled.connect(func(enabled: bool) -> void: carry_enabled = enabled)
	_menu.resume_requested.connect(_open_menu)
	_menu.hint_toggled.connect(_set_shift_hint)
	_menu.god_toggled.connect(func(enabled: bool) -> void: god_mode = enabled)
	_menu.skip_requested.connect(_kill_all_enemies)
	_menu.settings_requested.connect(_open_settings)
	_menu.new_run_requested.connect(_start_new_run)
	_menu.endless_test_requested.connect(_start_endless_test)
	_menu.endless_restart_requested.connect(_restart_endless_room)
	_menu.endless_next_requested.connect(_leave_room.bind(false))
	_menu.upgrade_grant_requested.connect(_grant_test_upgrade)
	_settings_menu = RogueSettingsMenu.new()
	_settings_menu.name = "RogueSettingsMenu"
	hud.add_child(_settings_menu)
	_settings_menu.apply_requested.connect(_apply_settings)
	_settings_menu.clear_enemies_requested.connect(_kill_all_enemies)
	_settings_menu.clear_drops_requested.connect(_clear_drops)
	_settings_menu.refill_requested.connect(_player.refill_pigments)
	_rogue_pause_menu = RoguePauseMenu.new()
	_rogue_pause_menu.name = "RoguePauseMenu"
	hud.add_child(_rogue_pause_menu)
	_rogue_pause_menu.resume_requested.connect(_close_menu)
	_rogue_pause_menu.language_changed.connect(_refresh_language)
	_rogue_pause_menu.title_requested.connect(_return_to_title)
	_ability_choice = AbilityChoice.new()
	_ability_choice.name = "AbilityChoice"
	hud.add_child(_ability_choice)
	_ability_choice.chosen.connect(_grant_ability_choice)


func _build_battle_viewport() -> void:
	_battle_viewport = SubViewport.new()
	_battle_viewport.name = "BattleViewport"
	_battle_viewport.size = BATTLE_SIZE
	_battle_viewport.world_2d = World2D.new()
	_battle_viewport.disable_3d = true
	_battle_viewport.gui_disable_input = true
	_battle_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_battle_viewport)
	_world.reparent(_battle_viewport, false)
	_camera = Camera2D.new()
	_camera.name = "BattleCamera"
	var map := _camera_map()
	var fit := minf(BATTLE_SIZE.x / map.size.x, BATTLE_SIZE.y / map.size.y)
	_camera.zoom = Vector2.ONE * minf(CAMERA_ZOOM, fit)
	_camera.position = map.get_center()
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = CAMERA_SMOOTHING
	_battle_viewport.add_child(_camera)
	_camera.make_current()
	var display := TextureRect.new()
	display.name = "BattleDisplay"
	display.texture = _battle_viewport.get_texture()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.position = Vector2.ZERO
	display.size = Vector2(BATTLE_SIZE)
	$HUD.add_child(display)
	$HUD.move_child(display, 0)
	_snap_camera.call_deferred()


## 摄像机必须始终看全的区域：房间加一圈边。
static func _camera_map() -> Rect2:
	return RogueArena.ROOM.grow(CAMERA_MAP_MARGIN)


## 摄像机中心的目标：跟着玩家，但夹在能看全 _camera_map() 的范围里。
func camera_target() -> Vector2:
	var map := _camera_map()
	var view := Vector2(BATTLE_SIZE) / _camera.zoom
	var slack := ((view - map.size) * 0.5).max(Vector2.ZERO)
	var center := map.get_center()
	return _player.global_position.clamp(center - slack, center + slack)


## 进房、传送后直接对准，不从上一个位置慢慢滑过来。
func _snap_camera() -> void:
	if _camera == null or not is_instance_valid(_player):
		return
	_camera.position = camera_target()
	_camera.reset_smoothing()


## 整个屏幕都是战场：鼠标在屏幕里就能瞄准（v0.6.48 起没有侧边栏）。
func playfield_canvas_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(BATTLE_SIZE))


func battle_pointer_position(canvas_pos: Vector2) -> Vector2:
	return _battle_viewport.get_canvas_transform().affine_inverse() * canvas_pos


## 世界坐标 → 屏幕（HUD）坐标。
func battle_canvas_position(world_pos: Vector2) -> Vector2:
	return _battle_viewport.get_canvas_transform() * world_pos


func _on_viewport_resize() -> void:
	_player.resume_input()
	var pointer := get_viewport().get_mouse_position()
	_player.set_board_pointer(battle_pointer_position(pointer), playfield_canvas_rect().has_point(pointer), null)


func _process(_delta: float) -> void:
	if _camera != null:
		_camera.position = camera_target()
	_rogue_hud.refresh_player(_player)
	_rogue_hud.set_player_screen_position(battle_canvas_position(_player.global_position))
	_banner.visible = _banner.modulate.a > 0.0 and not _banner.text.is_empty()
	_notice.visible = _notice.modulate.a > 0.0 and not _notice.text.is_empty()


func _update_tutorial_text() -> void:
	var lines := PackedStringArray()
	for entry in _room.get("labels", []):
		lines.append(GameText.t(entry[2]))
	_tutorial.text = " · ".join(lines)
	_tutorial.visible = not _tutorial.text.is_empty()


func _refresh_language() -> void:
	_update_tutorial_text()
	_update_spawn_status()
	_update_weapon_hud()
	_rogue_hud.set_room_description(GameText.t(_room_description))
	_rogue_hud.refresh_language(_player.player_state.upgrades)
	_rogue_arena.queue_redraw()
	for pickup in get_tree().get_nodes_in_group(&"shooter_weapon_pickups"):
		pickup.queue_redraw()
	for pickup in _ability_drops:
		if is_instance_valid(pickup):
			pickup.queue_redraw()
	if is_instance_valid(_boss):
		_update_boss_hud()
	elif in_branch:
		for enemy in _enemies.get_children():
			if enemy is ShooterRogueWeaponMaster:
				_update_master_hud(enemy)
				break
	_update_shift_hint(0.0)
	_notice.text = ""
	if _cleared:
		_show_banner(_endless_exit_hint() if _victory_continued else _clear_banner(), true)
	elif _banner.visible:
		var hints: Dictionary = _room.get("hints", {})
		_banner.text = GameText.t(str(hints.get(_active_wave, _room_title())))
	if _finished and endless_stage == 0:
		_update_defeat_text()


func _footer_label(parent: Control, id: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.name = id
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	## 消息叠在地图上，描一圈深色边才看得清。
	label.add_theme_color_override("font_outline_color", ShooterRogueHUD.OUTLINE)
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label

func _place_items() -> void:
	for entry in _room.get("weapons", []):
		var pickup := ShooterWeaponPickup.new()
		pickup.weapon = ROOM_WEAPONS[entry[2]]
		pickup.add_to_group(&"shooter_weapon_pickups")
		pickup.position = RogueArena.tile_to_px(float(entry[0]), float(entry[1]))
		_world.add_child(pickup)
	for record: Dictionary in lost_weapons.get(_room["id"], []):
		var pickup := ShooterWeaponPickup.new()
		pickup.weapon = ShooterExperimentSettings.WEAPONS[int(record["kind"])]
		pickup.rainbow_ammo = int(record.get("rainbow_ammo", ShooterWeapon.RAINBOW_AMMO))
		pickup.lost = true
		pickup.add_to_group(&"shooter_weapon_pickups")
		pickup.position = record["pos"]
		_world.add_child(pickup)
		_lost_pickups.append([pickup, record])


func _release_buckets(after_wave: int) -> void:
	if _buckets_released.has(after_wave):
		return
	_buckets_released[after_wave] = true
	var buckets: Array = RogueRooms.BOSS_BUCKETS.get(_room_encounter(), _room.get("buckets", []))
	for entry in buckets:
		if int(entry[4]) != after_wave:
			continue
		var hue: ShooterColor.Hue = HUES[entry[2]]
		## 容量 100 的是教学房的解锁桶，直接装满；其余按实验参数的「每桶补充颜料」。
		var amount := roundi(_player.pigment_limit(hue)) if int(entry[3]) >= 100 else _experiment_settings.barrel_amount
		_add_pigment_pickup(RogueArena.tile_to_px(float(entry[0]), float(entry[1])), hue, amount,
			ShooterPickup.Kind.PIGMENT_BARREL)


func _build_waves() -> void:
	if _boss_encounter():
		return
	if endless_stage > 0:
		_max_wave = EndlessRooms.WAVES
		return
	for entry in _room["groups"]:
		var group: Dictionary = entry
		var wave: int = group.get("wave", 0)
		if not _waves.has(wave):
			_waves[wave] = []
		for member in group["members"]:
			var spec := group.duplicate()
			spec["pos"] = RogueArena.tile_to_px(float(member[0]), float(member[1]))
			spec["hue"] = HUES[member[2]] if member.size() > 2 else HUES[group["color"]]
			(_waves[wave] as Array).append(spec)
		_max_wave = maxi(_max_wave, wave)


func _physics_process(delta: float) -> void:
	if get_tree().paused or _finished:
		return
	if god_mode and _player.health < _player.max_health:
		_player.heal(_player.max_health)
	_update_shift_hint(delta)
	_track_lost_weapons()
	_update_ability_drops()
	if not _pending_choices.is_empty():
		if not _cleared and _wave_timer.is_stopped() and not _summon_pending and _wave >= _max_wave and _alive_count() == 0:
			_release_buckets(_wave)
			_room_cleared()
		_present_ability_choice()
		if _choice_paused:
			return
	if _cleared:
		if _is_campaign_final_room() and not _victory_continued:
			if _pickups.get_child_count() == 0 and _ability_drops.is_empty():
				_show_victory()
			return
		_reveal_branch()
		_check_doors()
		return
	if _room.get("exit_open", false):
		_check_doors()
		## 走出口时场景已经在重载，这一帧不再推进波次（v0.6.47：宝库没打完也能走）。
		if _leaving:
			return
	_tick_boss_summons(delta)
	if _summon_pending or not _wave_timer.is_stopped():
		return
	var alive := _alive_count()
	if alive == 0:
		_release_buckets(_wave)
	if _wave >= _max_wave:
		if alive == 0:
			_room_cleared()
			_present_ability_choice()
		return
	var threshold := int(_rules["next_wave"])
	if alive > threshold:
		return
	var next := _wave + 1
	var gates: Dictionary = _room.get("gates", {})
	if gates.has(next) and _player.pigment_amount(HUES[gates[next]]) <= 0.0:
		if _gate_shown != next:
			_gate_shown = next
			var gate_hints: Dictionary = _room.get("gate_hints", {})
			_show_banner(GameText.t(str(gate_hints.get(next, ""))))
		return
	_begin_wave(next)


func _begin_wave(wave: int) -> void:
	if endless_stage > 0:
		_endless_planned_wave = wave
		_pending = EndlessRooms.plan_wave(_room, wave, _rogue_arena, _player.global_position)
		if _pending.is_empty():
			_rogue_arena.set_spawn_marks([], [])
			_wave_timer.start(0.25)
			return
	else:
		_wave = wave
		_pending = _waves.get(wave, [])
	var points: Array[Vector2] = []
	var colors: Array[Color] = []
	for spec: Dictionary in _pending:
		points.append(spec["pos"])
		colors.append(ShooterColor.PALETTE[spec["hue"]] if spec["hue"] != ShooterColor.Hue.BLACK else Color("#a7adbd"))
	_rogue_arena.set_spawn_marks(points, colors)
	var hints: Dictionary = _room.get("hints", {})
	_show_banner(GameText.t(str(hints.get(wave, GameText.f("第 %d 波", wave)))))
	_offer_wave_weapon(wave)
	_wave_timer.start(maxf(0.01, RogueSettings.value("spawn_warning")))
	_update_spawn_status()


func _spawn_pending_wave() -> void:
	if _endless_planned_wave > 0:
		if _pending.is_empty():
			_begin_wave(_endless_planned_wave)
			return
		if not EndlessRooms.spawn_is_clear(_rogue_arena, _pending, _player.global_position):
			# A marked wave stays in place until the player clears its spawn positions.
			_wave_timer.start(0.25)
			return
		_wave = _endless_planned_wave
		_endless_planned_wave = 0
	var core := _boss as ShooterRogueCoreBoss if _summon_pending else null
	if not _summon_pending and not _pending.is_empty():
		_active_wave = _wave
	var spawn_count := _pending.size()
	if is_instance_valid(core):
		spawn_count = mini(spawn_count, _core_summon_slots())
	for index in spawn_count:
		_spawn_room_enemy(_pending[index])
	_pending = []
	_summon_pending = false
	var no_points: Array[Vector2] = []
	var no_colors: Array[Color] = []
	_rogue_arena.set_spawn_marks(no_points, no_colors)
	_update_spawn_status()
	if is_instance_valid(core):
		core.finish_summon_wave()


func _spawn_wave_now(wave: int) -> void:
	if _waves.has(wave):
		_active_wave = wave
	for spec: Dictionary in _waves.get(wave, []):
		_spawn_room_enemy(spec)


func _boss_encounter() -> bool:
	return _room_encounter() != RogueRooms.Encounter.NORMAL


func _room_encounter() -> RogueRooms.Encounter:
	if endless_stage > 0:
		return _room["encounter"] as RogueRooms.Encounter
	match _room["id"]:
		RogueRooms.MID_BOSS_ROOM:
			return rolled_mid_boss if mid_boss_override == RogueRooms.Encounter.NORMAL else mid_boss_override
		RogueRooms.FINAL_BOSS_ROOM:
			return RogueRooms.Encounter.CORE
	return RogueRooms.Encounter.NORMAL


func _spawn_boss(encounter: RogueRooms.Encounter) -> void:
	match encounter:
		RogueRooms.Encounter.VINE:
			_boss = ShooterRogueVineBoss.new()
		RogueRooms.Encounter.CORE:
			var core := ShooterRogueCoreBoss.new()
			core.interlude_started.connect(_core_interlude_started)
			core.summons_requested.connect(_warn_core_summons)
			_boss = core
		_:
			_boss = ShooterRogueBoss.new()
	_boss.name = "Boss"
	_boss.variant = encounter
	var id: String = BOSS_CONFIG_IDS[encounter]
	_boss.settings = EndlessDifficulty.boss_settings(RogueSettings.boss_stats(id), endless_stage, encounter)
	_boss.position = RogueArena.ROOM.get_center() if encounter == RogueRooms.Encounter.VINE else RogueArena.tile_to_px(17.0, 8.0)
	_boss.facing = Vector2.LEFT
	if encounter == RogueRooms.Encounter.TRIANGLE:
		_boss.rotation = PI
	_boss.target = _player
	_boss.arena = _arena
	_boss.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_boss.experiment_settings = _experiment_settings
	_boss.attack_root = Node2D.new()
	_boss.attack_root.name = "BossAttacks"
	_world.add_child(_boss.attack_root)
	_boss.projectile_requested.connect(_spawn_boss_projectile)
	_connect_enemy_audio(_boss)
	_boss.laser_fired.connect(_battle_audio.play_cue.bind(ShooterBattleAudio.Cue.LASER_FIRE))
	_boss.attack_received.connect(_show_damage_number.bind(_boss))
	_boss.dash_traveled.connect(_enemy_skill_effects.add_dash_travel)
	_boss.health_changed.connect(func(_current: float, _maximum: int) -> void: _update_boss_hud())
	_boss.health_changed.connect(_boss_shed)
	_boss.phase_changed.connect(_boss_phase_changed)
	_boss.died.connect(_enemy_died.bind(_boss))
	_enemies.add_child(_boss)
	_update_boss_hud()


func _spawn_boss_projectile(origin: Vector2, direction: Vector2, from_player: bool, damage: float,
		hue: ShooterColor.Hue) -> void:
	var projectile := _spawn_projectile(origin, direction, from_player, damage, hue)
	if projectile != null:
		projectile.launch_speed = _boss.boss_projectile_speed()
		projectile.splash_duration = _boss.boss_splash_duration()
		_boss.attack_projectiles = _boss.attack_projectiles.filter(func(shot: Variant) -> bool: return is_instance_valid(shot))
		_boss.attack_projectiles.append(projectile)


func _update_boss_hud() -> void:
	if not is_instance_valid(_boss) or _boss.health <= 0.0:
		_rogue_hud.set_boss("", 0.0, 0.0, "")
		return
	var title: String = ShooterRogueBossTuning.NAMES[BOSS_CONFIG_IDS[_boss.variant]]
	var stage := GameText.f("阶段 %d", _boss.phase)
	if _boss.variant == RogueRooms.Encounter.CORE and _boss.state == ShooterRogueBoss.State.TRANSITION:
		stage = GameText.t("转场 · 无敌")
	_rogue_hud.set_boss(title, _boss.health, _boss.max_health, stage)
	if endless_stage == 0:
		_rogue_hud.set_room_description(GameText.f("这是%s Boss 的关卡和阶段介绍", title))


func _core_interlude_started() -> void:
	_update_boss_hud()
	_show_banner(GameText.t("虚色之核 · 躲避转场弹幕"))


func _boss_phase_changed(_phase: int) -> void:
	_update_boss_hud()
	_release_buckets(1)
	if _boss.variant == RogueRooms.Encounter.TRIANGLE:
		_show_banner(GameText.t("赤焰三角 · 第二阶段 · 双重火焰环与双波火球"))
		return
	if _boss.variant == RogueRooms.Encounter.VINE:
		_show_banner(GameText.t("藤蔓方阵 · 第二阶段 · 双色攻势与双波激光"))
		return
	if _boss.variant == RogueRooms.Encounter.CORE:
		_show_banner(GameText.t("虚色之核 · 第二阶段 · 用火痕染色"))
		return
	_show_banner(GameText.t("潮汐圆环 · 第二阶段 · 蓝色防御"))
	_warn_green_summons(int(_boss.settings["summon_count"]))


func _tick_boss_summons(delta: float) -> void:
	if _boss == null or _boss.variant != RogueRooms.Encounter.RING or _boss.phase != 2 or _summon_pending:
		return
	var missing := int(_boss.settings["summon_count"]) - (_alive_count() - 1)
	if missing <= 0:
		return
	if _summon_delay < 0.0:
		_summon_delay = float(_boss.settings["summon_interval"]) * _rng.randf_range(0.75, 1.25)
	_summon_delay -= delta
	if _summon_delay <= 0.0:
		_summon_delay = -1.0
		_warn_green_summons(missing)


func _warn_green_summons(desired: int) -> void:
	var specs: Array[Dictionary] = []
	for index in desired:
		specs.append({"type": "M02", "beh": "追击", "hue": ShooterColor.Hue.GREEN})
	_warn_boss_summons(specs)


func _warn_core_summons() -> void:
	if _summon_pending:
		return
	var specs: Array[Dictionary] = []
	for index in mini(2, _core_summon_slots()):
		var type: String = CORE_SUMMON_TYPES[_rng.randi_range(0, CORE_SUMMON_TYPES.size() - 1)]
		var hue := ShooterColor.PIGMENTS[_rng.randi_range(0, ShooterColor.PIGMENTS.size() - 1)]
		specs.append({"type": type, "beh": "追击", "hue": hue, "splash": _boss.boss_splash_duration()})
	_warn_boss_summons(specs)
	if not _summon_pending:
		(_boss as ShooterRogueCoreBoss).finish_summon_wave()


func _core_summon_slots() -> int:
	return maxi(0, CORE_SUMMON_LIMIT - (_alive_count() - 1))


func _warn_boss_summons(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var points: Array[Vector2] = []
	var colors: Array[Color] = []
	var tiles := [Vector2(6, 4), Vector2(6, 12), Vector2(12, 4), Vector2(12, 12), Vector2(18, 4), Vector2(18, 12),
		Vector2(21, 4), Vector2(21, 12), Vector2(5, 8), Vector2(9, 8), Vector2(22, 8), Vector2(14, 8)]
	tiles.shuffle()
	for tile: Vector2 in tiles:
		if points.size() >= specs.size():
			break
		var at := RogueArena.tile_to_px(tile.x, tile.y)
		if at.distance_to(_player.global_position) < 42.0:
			continue
		if _enemies.get_children().any(func(enemy: Node2D) -> bool:
			return not enemy.is_queued_for_deletion() and enemy.global_position.distance_to(at) < (
				ShooterRogueBoss.TIDE_RADIUS + ShooterFighter.BODY_RADIUS if enemy == _boss else 32.0)):
			continue
		var spec := specs[points.size()]
		spec["pos"] = at
		spec["summon"] = true
		points.append(at)
		colors.append(ShooterColor.PALETTE[spec["hue"]])
		_pending.append(spec)
	if not _pending.is_empty():
		_summon_pending = true
		_rogue_arena.set_spawn_marks(points, colors)
		_wave_timer.start(maxf(0.01, RogueSettings.value("spawn_warning")))


func _spawn_room_enemy(spec: Dictionary) -> void:
	if spec["type"] == "E02":
		_spawn_weapon_master(spec)
		return
	var ranged: bool = RogueRooms.TYPES[spec["type"]]["ranged"]
	var stats := EndlessDifficulty.enemy_stats(RogueSettings.type_stats(spec["type"]), endless_stage)
	var at: Vector2 = spec["pos"]
	var enemy := (RANGED_ENEMY if ranged else MELEE_ENEMY).instantiate() as ShooterEnemy
	enemy.position = at
	enemy.target = _player
	enemy.arena = _arena
	enemy.tuning = _tuning
	enemy.combat_color = spec["hue"]
	enemy.pigment_experiment = true
	enemy.apply_experiment_stats(_experiment_settings)
	var skills := _spec_skills(spec)
	var health := float(stats["hp"])
	if not skills.is_empty():
		health *= RogueSettings.value("skill_hp_scale")
	enemy.max_health = maxi(1, roundi(health))
	enemy.one_hit = spec.get("summon", false)
	enemy.move_speed = maxf(1.0, float(stats["speed"]))
	enemy.attack_damage = maxi(1, roundi(float(stats["damage"])))
	enemy.attack_interval = float(stats["interval"])
	enemy.windup_time = minf(float(stats["windup"]), enemy.attack_interval * 0.5)
	enemy.attack_range = float(stats["range"])
	enemy.spread_shots = maxi(1, roundi(float(stats["shots"])))
	enemy.spread_degrees = float(stats["spread"])
	enemy.splash_duration = float(spec.get("splash", stats["splash"]))
	enemy.elite = RogueRooms.TYPES[spec["type"]].get("elite", false)
	enemy.attack_knockback = float(stats.get("push", 0.0))
	enemy.knockback_scale = float(stats.get("kb", 1.0))
	enemy.behavior = _make_behavior(spec, ranged, at, skills)
	enemy.set_meta(&"rogue_type", spec["type"])
	var size := float(RogueRooms.TYPES[spec["type"]].get("size", 1.0))
	if size != 1.0:
		enemy.scale = Vector2.ONE * size
	enemy.facing = Vector2.from_angle(deg_to_rad(float(spec.get("f", 180.0))))
	enemy.attack_received.connect(_show_damage_number.bind(enemy))
	_connect_enemy_audio(enemy)
	enemy.dash_traveled.connect(_enemy_skill_effects.add_dash_travel)
	enemy.recolor_completed.connect(_enemy_skill_effects.add_recolor)
	enemy.projectile_requested.connect(_spawn_enemy_projectile.bind(enemy))
	enemy.died.connect(_enemy_died.bind(enemy))
	_enemies.add_child(enemy)


## 第 4.5 关的黑色精英「武器大师」：独立的连招状态机，数值在 Boss 页「武器大师」分组；
## 算 Boss 一类，推不动也打不断。
func _spawn_weapon_master(spec: Dictionary) -> void:
	var master := ShooterRogueWeaponMaster.new()
	master.settings = RogueSettings.boss_stats("master")
	master.position = spec["pos"]
	master.target = _player
	master.arena = _arena
	master.tuning = _tuning
	master.experiment_settings = _experiment_settings
	master.knockback_scale = 0.0
	master.facing = Vector2.from_angle(deg_to_rad(float(spec.get("f", 180.0))))
	master.set_meta(&"rogue_type", spec["type"])
	master.attack_received.connect(_show_damage_number.bind(master))
	_connect_enemy_audio(master)
	master.master_shot.connect(_spawn_master_shot)
	master.died.connect(_enemy_died.bind(master))
	master.health_changed.connect(func(_current: float, _maximum: int) -> void: _update_master_hud(master))
	master.move_changed.connect(_update_master_hud.bind(master))
	_enemies.add_child(master)
	_update_master_hud(master)


func _update_master_hud(master: ShooterRogueWeaponMaster) -> void:
	if not is_instance_valid(master) or master.health <= 0.0:
		_rogue_hud.set_boss("", 0.0, 0.0, "")
		return
	_rogue_hud.set_boss(GameText.t("武器大师"), master.health, master.max_health, master.current_label())


func _spawn_master_shot(origin: Vector2, direction: Vector2, damage: float, speed: float, reach: float,
		push: float, stun: float) -> void:
	var projectile := _spawn_projectile(origin, direction, false, damage, ShooterColor.Hue.BLACK, speed, reach)
	if projectile == null:
		return
	projectile.launch_speed = speed
	projectile.knockback = push
	projectile.hit_stun = stun


## 敌人子弹带上该类型的「击退玩家」。
func _spawn_enemy_projectile(
	origin: Vector2, direction: Vector2, from_player: bool, damage: float, hue: ShooterColor.Hue,
	enemy: ShooterEnemy
) -> void:
	var projectile := _spawn_projectile(origin, direction, from_player, damage, hue)
	if projectile != null and is_instance_valid(enemy):
		projectile.knockback = enemy.attack_knockback


## 房间数据里一组敌人的技能：skill 字段可以是一个名字或名字列表（dash 冲刺、recolor 变色）。
static func _spec_skills(spec: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var value: Variant = spec.get("skill", [])
	if value is String:
		result.append(value)
	else:
		for entry in value:
			result.append(str(entry))
	return result


func _make_behavior(spec: Dictionary, ranged: bool, at: Vector2, skills: Array[String]) -> ShooterEnemyBehavior:
	var radius := float(spec.get("r", 3.0)) * RogueArena.TILE
	var parameters := _behavior_parameters(radius, skills)
	var preset: ShooterEnemyBehavior.Preset = ShooterEnemyBehavior.Preset.MELEE_CHASE
	if ranged:
		preset = ShooterEnemyBehavior.Preset.RANGED_STATIONARY
	var mode: RogueEnemyBehavior.Mode = RogueEnemyBehavior.Mode.CHASE
	match str(spec["beh"]):
		"游荡":
			mode = RogueEnemyBehavior.Mode.WANDER
			preset = ShooterEnemyBehavior.Preset.WANDER_DISCOVERY
		"警戒":
			mode = RogueEnemyBehavior.Mode.ALERT
		"巡逻":
			mode = RogueEnemyBehavior.Mode.PATROL
		"风筝":
			mode = RogueEnemyBehavior.Mode.KITE
		"包抄":
			mode = RogueEnemyBehavior.Mode.FLANK
		"据守":
			mode = RogueEnemyBehavior.Mode.HOLD
		"静止":
			mode = RogueEnemyBehavior.Mode.STATIC
	var behavior := RogueEnemyBehavior.new(mode, preset, parameters, at)
	behavior.skills = skills
	for point in spec.get("route", []):
		behavior.route.append(RogueArena.tile_to_px(float(point[0]), float(point[1])))
	behavior.loop_route = spec.get("loop", false)
	if mode == RogueEnemyBehavior.Mode.PATROL:
		behavior.start_near(at)
	behavior.keep_distance = float(spec.get("r", 5.0)) * RogueArena.TILE
	behavior.wander_radius = radius
	behavior.detect_distance = _experiment_settings.behavior_parameters.discovery_distance
	if mode == RogueEnemyBehavior.Mode.PATROL:
		behavior.detect_distance = RogueSettings.value("patrol_detect")
	behavior.set_leash(float(spec.get("leash", 0.0)) * RogueArena.TILE, at)
	return behavior


## 复制实验参数里的行为参数，把游荡范围换成这一组敌人的设定。技能是否开启只看房间数据（skills），
## 「行为参数」页的启用勾选在肉鸽测试里不生效，概率、冷却、距离等照常生效。
func _behavior_parameters(wander_radius: float, skills: Array[String]) -> ShooterEnemyBehavior.Parameters:
	var source := _experiment_settings.behavior_parameters
	var copy := ShooterEnemyBehavior.Parameters.new()
	for field in ["alert_distance", "discovery_distance", "lose_sight_time", "wander_interval",
			"pursuit_chance", "pursuit_time", "dash_speed", "dash_distance", "dash_damage", "dash_stun",
			"dash_knockback", "react_min_knockback", "rush_chance", "rush_speed_scale", "rush_time",
			"cover_chance", "cover_time", "cover_distance"]:
		copy.set(field, source.get(field))
	for skill_name in ["dash", "recolor"]:
		var from: ShooterEnemyBehavior.Skill = source.get(skill_name)
		var to: ShooterEnemyBehavior.Skill = copy.get(skill_name)
		for field in ["enabled", "chance", "cooldown", "minimum_distance", "maximum_distance",
				"requires_sight", "charge"]:
			to.set(field, from.get(field))
	copy.dash.enabled = "dash" in skills
	copy.recolor.enabled = "recolor" in skills
	if endless_stage > 0:
		var cooldown := EndlessDifficulty.cooldown_multiplier(endless_stage)
		copy.dash.cooldown *= cooldown
		copy.recolor.cooldown *= cooldown
		copy.dash_damage = ceili(copy.dash_damage * EndlessDifficulty.damage_multiplier(endless_stage))
	copy.wander_radius = wander_radius
	return copy


func _enemy_died(enemy: ShooterEnemy) -> void:
	if enemy == _boss:
		_battle_audio.play_cue(ShooterBattleAudio.Cue.BOSS_DEFEAT)
		_last_kill_at = enemy.global_position
		ShooterDeathBurst.spawn(_world, _boss.global_position, _player.global_position, _boss.death_burst_hues(), 2.8)
		_boss.clear_attacks()
		_clear_room_hostiles()
		if _summon_pending:
			_wave_timer.stop()
			_pending.clear()
			_summon_pending = false
			_rogue_arena.set_spawn_marks([], [])
		_update_boss_hud()
		_drop_abilities(enemy, true)
		enemy.queue_free()
		_boss = null
		_update_spawn_status.call_deferred()
		return
	if _finished:
		enemy.queue_free()
		return
	_last_kill_at = enemy.global_position
	if enemy is ShooterRogueWeaponMaster:
		_battle_audio.play_cue(ShooterBattleAudio.Cue.BOSS_DEFEAT)
		_rogue_hud.set_boss("", 0.0, 0.0, "")
		_clear_room_hostiles()
	_show_enemy_death(enemy)
	_chain_reaction(enemy)
	_drop_abilities(enemy, false)
	_drop_loot(enemy)
	enemy.queue_free()
	_update_spawn_status.call_deferred()


## 敌人掉能力（教学房不掉）：普通怪按「普通怪掉普通能力%」掉一个普通能力；精英必掉普通能力，
## 普通能力走过去自动拾取，清房时自动收下。精英按稀有率登记选项，Boss 必定登记。
func _drop_abilities(enemy: ShooterEnemy, boss: bool) -> void:
	if _is_tutorial():
		return
	var common := 100.0 if boss else (RogueSettings.value("elite_ability_drop") if enemy.elite else RogueSettings.value("ability_drop"))
	var rare := 0.0
	if boss or enemy is ShooterRogueWeaponMaster:
		rare = 100.0
	elif enemy.elite:
		rare = RogueSettings.value("elite_rare_drop")
	var at := enemy.global_position
	if _loot_rng.randf() * 100.0 < common:
		_spawn_ability(at + Vector2(-22.0, 0.0), _draw_ability(upgrade_pool))
	if _loot_rng.randf() * 100.0 < rare:
		_pending_choices.append(RewardKind.RARE)


func _draw_ability(pool: Array[ShooterUpgrade]) -> ShooterUpgrade:
	var candidates: Array[ShooterUpgrade] = []
	for upgrade in pool:
		if _player.player_state.upgrades.can_grant(upgrade):
			candidates.append(upgrade)
	if candidates.is_empty():
		return null
	return candidates[_loot_rng.randi_range(0, candidates.size() - 1)]


func _spawn_ability(at: Vector2, upgrade: ShooterUpgrade) -> void:
	if upgrade == null:
		return
	var pickup := ShooterUpgradePickup.new()
	pickup.upgrade = upgrade
	pickup.position = at.clamp(RogueArena.ROOM.position + Vector2(30.0, 30.0), RogueArena.ROOM.end - Vector2(30.0, 30.0))
	_world.add_child.call_deferred(pickup)
	_ability_drops.append(pickup)


func _update_ability_drops() -> void:
	for pickup in _ability_drops.duplicate():
		if not is_instance_valid(pickup):
			_ability_drops.erase(pickup)
		elif pickup.is_inside_tree() and _player.global_position.distance_to(pickup.global_position) <= ShooterUpgradePickup.REACH:
			_collect_ability(pickup)


func _collect_ability(pickup: ShooterUpgradePickup) -> void:
	_ability_drops.erase(pickup)
	if _player.player_state.upgrades.grant(pickup.upgrade):
		_battle_audio.play_cue(ShooterBattleAudio.Cue.PICKUP)
		var rare := pickup.upgrade.rarity == ShooterUpgrade.RARE
		var text := (GameText.t("稀有 · ") if rare else "") + pickup.upgrade.display_title()
		## 同一帧收下多个普通能力时合成一条提示。
		var frame := Engine.get_process_frames()
		if frame == _ability_notice_frame:
			_ability_notice += GameText.t("　＋　") + text
		else:
			_ability_notice = text
		_ability_notice_frame = frame
		_show_notice(GameText.t("获得能力 · ") + _ability_notice)
	pickup.queue_free()


## 颜料循环（v0.6.19）：
## ① 克制返还：敌人死后，玩家用克制色打它花掉的颜料（克制色造成的伤害 × 每点伤害耗颜料）按「克制返还 %」
##    变成同色颜料直接飞回玩家。用对颜色打，颜料就转得起来；打错颜色、同色挨打的消耗不返还。
## ② 敌人掉自己的颜色：按它的最大生命折算（生命 × 每点伤害耗颜料 × 「敌人掉自己的颜色 %」）落在地上，
##    给下一种颜色备弹。精英乘精英掉落倍率，色虫这类按类型的 loot 缩小。
## 黑色敌人被打死掉三种颜色，按玩家各色缺口加权。全部再乘房间掉落倍率。
## 「每点伤害耗颜料」为 0（按发射扣）时退回旧规则：掉固定量的敌人颜色。
func _drop_loot(enemy: ShooterEnemy) -> void:
	var drop := float(_rules["drop"])
	if drop <= 0.0:
		return
	var bonus: float = RogueSettings.value("elite_drop_scale") if enemy.elite else 1.0
	if enemy.has_meta(&"rogue_type"):
		bonus *= float(RogueRooms.TYPES[str(enemy.get_meta(&"rogue_type"))].get("loot", 1.0))
	var heal := roundi(_experiment_settings.heal_amount * drop * bonus)
	var rate := _experiment_settings.pigment_per_damage
	_refund_counter_pigment(enemy, rate * drop)
	var hue := enemy.combat_color
	if hue in ShooterColor.PIGMENTS:
		var amount := 0.0
		if _loot_rng.randi_range(1, 100) <= _experiment_settings.pigment_drop_chance:
			if rate > 0.0:
				amount = enemy.max_health * rate * RogueSettings.value("own_drop") / 100.0 * drop * bonus
			else:
				amount = _experiment_settings.pigment_drop_amount * drop * bonus
		if amount >= 0.5 or heal > 0:
			_add_pigment_pickup(enemy.global_position, hue, roundi(amount), ShooterPickup.Kind.PIGMENT, heal)
	elif hue == ShooterColor.Hue.BLACK:
		_drop_black_loot(enemy.global_position, RogueSettings.value("black_drop") * drop * bonus, heal)


## 克制返还：小数部分按颜色攒着，凑够 1 点再飞，色虫这种小怪也不会白打。
func _refund_counter_pigment(enemy: ShooterEnemy, scale: float) -> void:
	var share := (RogueSettings.value("counter_refund")
		+ _player.player_state.upgrades.modifier(ShooterUpgrade.REFUND_BONUS)) / 100.0 * scale
	if share <= 0.0:
		return
	var index := 0
	for hue: ShooterColor.Hue in enemy.counter_dealt:
		var amount := float(enemy.counter_dealt[hue]) * share + float(_refund_carry.get(hue, 0.0))
		var whole := floori(amount)
		_refund_carry[hue] = amount - whole
		if whole <= 0:
			continue
		var at := enemy.global_position + Vector2.from_angle(index * 2.1) * 10.0
		var pickup := _add_pigment_pickup(at, hue, whole, ShooterPickup.Kind.PIGMENT)
		pickup.attract(0.08, false)
		index += 1


## 黑色掉落：总量分给三种颜色，每色保底 15%，其余 55% 按缺口（上限减当前）比例分配。
func _drop_black_loot(at: Vector2, total: float, heal: int) -> void:
	if total <= 0.0:
		return
	var missing: Array[float] = []
	var sum := 0.0
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var gap := maxf(0.0, _player.pigment_limit(hue) - _player.pigment_amount(hue))
		missing.append(gap)
		sum += gap
	for index in range(ShooterColor.PIGMENTS.size()):
		var share := 1.0 / 3.0 if sum <= 0.0 else 0.15 + 0.55 * missing[index] / sum
		var amount := maxi(1, roundi(total * share))
		var offset := Vector2.from_angle(TAU * index / 3.0 - PI / 2.0) * 18.0
		_add_pigment_pickup(at + offset, ShooterColor.PIGMENTS[index], amount, ShooterPickup.Kind.PIGMENT,
			heal if index == 0 else 0)


## Boss（含武器大师）倒下时清场：剩下的小怪原地碎掉（照常掉颜料，不掉能力、不触发连锁），
## 场上所有敌方子弹消失。Boss 自己的地火、水墙、泡泡、藤蔓、激光等由 clear_attacks() 清掉。
func _clear_room_hostiles() -> void:
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		if enemy == null or enemy == _boss or enemy.is_queued_for_deletion() or enemy.health <= 0.0:
			continue
		_show_enemy_death(enemy)
		_drop_loot(enemy)
		enemy.health = 0.0
		enemy.hide()
		enemy.set_physics_process(false)
		enemy.collision_layer = 0
		enemy.remove_from_group(&"shooter_enemies")
		enemy.queue_free()
	for node in get_tree().get_nodes_in_group(&"shooter_projectiles"):
		var projectile := node as ShooterProjectile
		if projectile != null and not projectile.from_player:
			projectile.hide()
			projectile.set_physics_process(false)
			projectile.remove_from_group(&"shooter_projectiles")
			projectile.queue_free()


func _alive_count() -> int:
	var alive := 0
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		if enemy != null and not enemy.is_queued_for_deletion() and enemy.health > 0.0:
			alive += 1
	return alive


func _room_cleared() -> void:
	_cleared = true
	_clear_weapons = _collect_offered_weapons()
	_rogue_arena.exit_open = not _is_campaign_final_room()
	_rogue_arena.queue_redraw()
	_spawn_clear_reward()
	_attract_leftovers()
	for pickup in _ability_drops.duplicate():
		if is_instance_valid(pickup):
			_collect_ability(pickup)
	if endless_stage > 0 and run_step + 1 == endless_rooms.size():
		_exit_needs_reentry = _player_at_exit()
	_clear_weapon_dropped = _drop_reward_weapon()
	if not claimed_upgrade_rooms.has(_room["id"]):
		_pending_choices.append(RewardKind.ROOM_CLEAR)
	_show_banner(_clear_banner(), true)
	_update_spawn_status()


func _clear_banner() -> String:
	var text := GameText.t("房间清空！走进右边的绿色出口进入下一个房间")
	if endless_stage > 0 and run_step + 1 == endless_rooms.size():
		text = GameText.t("房间清空！走进右边的绿色出口进入下一大关")
		if _exit_needs_reentry:
			text = GameText.t("房间清空！先离开门口，再走进绿色出口")
	elif _room["id"] == RogueRooms.FINAL_BOSS_ROOM:
		text = GameText.t("最后一个房间清空！")
	if _rogue_arena.branch_hidden:
		text += GameText.t("。上方墙上好像有道裂缝")
	elif _rogue_arena.has_branch:
		var branch: Dictionary = RogueRooms.ROOMS[RogueRooms.index_of(RogueRooms.BRANCH_ROOM)]
		text += GameText.f("，上方黄色岔路通往%s", GameText.t(branch["name"]))
	if _clear_weapon_dropped:
		if endless_stage > 0:
			text += "\n" + GameText.t("虚色之核掉落了彩虹枪，靠近后按 E 拾取")
		else:
			text = GameText.f("武器大师掉落了彩虹枪（%d 发），靠近后按 E 拾取，再走右边出口", ShooterWeapon.RAINBOW_AMMO)
	if not _clear_weapons.is_empty():
		var titles := PackedStringArray(_clear_weapons.map(GameText.t))
		text += GameText.f("\n没捡的武器已放进武器栏：%s（数字键或 Tab 切换）", GameText.t("、").join(titles))
	return text


## ===== 肉鸽能力（v0.6.27）=====

func _apply_magnet() -> void:
	ShooterPickup.magnet_radius = RogueSettings.value("pickup_magnet") * maxf(0.0,
		1.0 + _player.player_state.upgrades.modifier(ShooterUpgrade.MAGNET_SCALE))


## 每个待选奖励按授予上限重新筛选池，再显示一到两个选项。
func _present_ability_choice() -> void:
	while not _pending_choices.is_empty():
		var rare := _pending_choices[0] == RewardKind.RARE
		_choice_options = _draw_reward_options(rare_pool if rare else upgrade_pool)
		if not _choice_options.is_empty():
			_choice_paused = true
			get_tree().paused = true
			_player.resume_input()
			_ability_choice.open(_choice_options, rare)
			return
		_pending_choices.pop_front()
	_close_ability_choice()


func _draw_reward_options(pool: Array[ShooterUpgrade]) -> Array[ShooterUpgrade]:
	var candidates: Array[ShooterUpgrade] = []
	var seen: Dictionary[StringName, bool] = {}
	for upgrade in pool:
		if upgrade != null and upgrade.id not in seen and _player.player_state.upgrades.can_grant(upgrade):
			seen[upgrade.id] = true
			candidates.append(upgrade)
	var options: Array[ShooterUpgrade] = []
	for index in mini(2, candidates.size()):
		var chosen := _loot_rng.randi_range(0, candidates.size() - 1)
		options.append(candidates[chosen])
		candidates.remove_at(chosen)
	return options


func _grant_ability_choice(upgrade: ShooterUpgrade) -> void:
	if not _choice_paused or upgrade not in _choice_options:
		return
	_choice_options.clear()
	if _player.player_state.upgrades.grant(upgrade):
		var kind: RewardKind = _pending_choices.pop_front()
		_battle_audio.play_cue(ShooterBattleAudio.Cue.PICKUP)
		if kind == RewardKind.ROOM_CLEAR:
			claimed_upgrade_rooms[_room["id"]] = true
		_show_notice((GameText.t("获得稀有能力 · ") if kind == RewardKind.RARE else GameText.t("获得强化 · ")) + upgrade.display_title())
	_present_ability_choice.call_deferred()


func _close_ability_choice() -> void:
	if not _choice_paused:
		return
	_choice_paused = false
	_ability_choice.hide()
	_player.resume_input()
	get_tree().paused = false


func _exit_tree() -> void:
	if _choice_paused:
		get_tree().paused = false


## 「分身」：有这项能力就在玩家身边放一个分身；分身被打死时能力也失去（之后才可能再掉）。
func _sync_clone() -> void:
	var wanted := _player.player_state.has_rare(ShooterUpgrade.RARE_CLONE) and _player.health > 0.0
	if wanted and not is_instance_valid(_clone):
		_clone = ShooterPlayerClone.new()
		_clone.player = _player
		_clone.died.connect(_on_clone_died)
		_world.add_child(_clone)
	elif not wanted and is_instance_valid(_clone):
		_clone.queue_free()
		_clone = null


func _on_clone_died() -> void:
	if is_instance_valid(_clone):
		ShooterDeathBurst.spawn(_world, _clone.global_position, _player.global_position, [_clone.combat_color], 0.8)
		_clone.queue_free()
	_clone = null
	_player.player_state.upgrades.remove(ShooterUpgrade.RARE_CLONE)
	_show_notice(GameText.t("分身被打散了（「分身」能力已失去，之后可能再掉）"))


## 「连锁反应」：克制色打死的怪炸开，对周围敌人造成同色伤害；被炸死的若也被克制，会接着炸。
func _chain_reaction(enemy: ShooterEnemy) -> void:
	if not _player.player_state.has_rare(ShooterUpgrade.RARE_CHAIN):
		return
	var hue := enemy.last_attack_color
	if ShooterColor.relation(hue, enemy.combat_color) != ShooterColor.Relation.ADVANTAGE:
		return
	var at := enemy.global_position
	get_tree().create_timer(CHAIN_DELAY, false).timeout.connect(_chain_explode.bind(at, hue))


func _chain_explode(at: Vector2, hue: ShooterColor.Hue) -> void:
	if _finished or not is_inside_tree():
		return
	ShooterRingFx.spawn(_world, at, CHAIN_RADIUS, ShooterColor.PALETTE[hue].lightened(0.25), 0.28)
	var damage := CHAIN_DAMAGE * maxf(0.0, 1.0 + _player.player_state.upgrades.modifier(ShooterUpgrade.DAMAGE_SCALE))
	for node in _enemies.get_children():
		var target := node as ShooterEnemy
		if target == null or target.health <= 0.0 or target.global_position.distance_to(at) > CHAIN_RADIUS:
			continue
		var outward := at.direction_to(target.global_position)
		target.receive_attack(damage, hue, outward, target.global_position)
		target.colored_knockback(outward * 60.0, 0.1, hue)


## 玩家开枪：在父类基础上加上「击退距离」、「爆裂弹」，有分身时分身同步开一枪（伤害 50%，不耗颜料）。
func _spawn_weapon_projectile(
	origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue, speed: float, reach: float
) -> ShooterProjectile:
	var projectile := super._spawn_weapon_projectile(origin, direction, damage, hue, speed, reach)
	if projectile == null:
		return null
	projectile.knockback *= _player.player_state.knockback_dealt_scale()
	_arm_burst(projectile)
	if is_instance_valid(_clone) and _clone.health > 0.0:
		var echo := _spawn_projectile(_clone.global_position, direction, true, damage * ShooterPlayerClone.DAMAGE_SCALE,
			hue, speed, reach)
		if echo != null:
			echo.knockback = projectile.knockback
			echo.hit_stun = projectile.hit_stun
			echo.rainbow = projectile.rainbow
			echo.volley = projectile.volley + 7919
			_arm_burst(echo)
	return projectile


func _arm_burst(projectile: ShooterProjectile) -> void:
	if _player.player_state.has_rare(ShooterUpgrade.RARE_BURST):
		projectile.burst = true
		projectile.burst_requested.connect(_spawn_burst)


## 「爆裂弹」：命中处往前分裂出红、绿、蓝三颗小弹，各 30% 伤害，不再分裂，不耗颜料。
func _spawn_burst(at: Vector2, direction: Vector2, damage: float) -> void:
	for index in range(ShooterColor.PIGMENTS.size()):
		var heading := direction.rotated(deg_to_rad(-35.0 + 35.0 * index))
		var shard := _spawn_projectile(at + heading * 26.0, heading, true, damage * BURST_SCALE,
			ShooterColor.PIGMENTS[index], 620.0, 200.0)
		if shard != null:
			shard.knockback = 8.0


## 「剑气」：剑转到最快后每圈甩出一道月牙，飞 360 px，带剑一半的击退。
func _spawn_sword_wave(origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue) -> void:
	var wave := _spawn_projectile(origin + direction * 30.0, direction, true, damage, hue, 560.0, 360.0)
	if wave == null:
		return
	var sword := _experiment_settings.weapon_stats[ShooterWeapon.Kind.SWORD]
	wave.wave = true
	wave.shooter = _player
	wave.knockback = sword.knockback * 0.5 * _player.player_state.knockback_dealt_scale()
	wave.hit_stun = sword.hit_stun



func _on_upgrades_changed() -> void:
	var inventory := _player.player_state.upgrades
	run_upgrades = inventory.snapshot()
	_player.refresh_upgrade_stats(true)
	_apply_magnet()
	_sync_clone()
	_rogue_hud.refresh_upgrades(inventory)
	_rogue_hud.refresh_player(_player)


func _grant_test_upgrade(id: StringName) -> void:
	if _finished:
		return
	for upgrade in upgrade_pool + rare_pool:
		if upgrade != null and upgrade.id == id:
			if _player.player_state.upgrades.grant(upgrade):
				_show_notice(GameText.t("已添加测试强化 · ") + upgrade.display_title())
			return


static func _capture_upgrade_progress() -> Dictionary:
	return {"upgrades": run_upgrades.duplicate(), "claimed": claimed_upgrade_rooms.duplicate(),
		"weapons": run_weapons.duplicate()}


static func _restore_upgrade_progress(progress: Dictionary) -> void:
	run_upgrades = (progress.get("upgrades", {}) as Dictionary).duplicate()
	claimed_upgrade_rooms = (progress.get("claimed", {}) as Dictionary).duplicate()
	run_weapons = (progress.get("weapons", []) as Array).duplicate()


## 清房后掉落房间的奖励武器（彩虹枪），放在最后一个敌人倒下的地方。没有奖励时返回 false。
func _drop_reward_weapon() -> bool:
	var kind := str(_room.get("reward_weapon", ""))
	if endless_stage > 0 and _room_encounter() == RogueRooms.Encounter.CORE:
		var held := _player.player_state.special_weapon
		if held == null or held.kind != ShooterWeapon.Kind.RAINBOW:
			kind = "rainbow"
	if kind.is_empty() or not ROOM_WEAPONS.has(kind):
		return false
	var pickup := ShooterWeaponPickup.new()
	pickup.weapon = ROOM_WEAPONS[kind]
	pickup.add_to_group(&"shooter_weapon_pickups")
	var at := _last_kill_at if _last_kill_at != Vector2.ZERO else RogueArena.ROOM.get_center()
	pickup.position = at.clamp(RogueArena.ROOM.position + Vector2(40.0, 40.0), RogueArena.ROOM.end - Vector2(40.0, 40.0))
	_world.add_child(pickup)
	return true


## 这一波送的新武器：房间数据 wave_weapons 里 {波次: [x, y, 武器]}，在波次开始时出现在地上。
func _offer_wave_weapon(wave: int) -> void:
	var offers: Dictionary = _room.get("wave_weapons", {})
	if not offers.has(wave):
		return
	var entry: Array = offers[wave]
	var kind := str(entry[2])
	var offered: ShooterWeapon = ROOM_WEAPONS[kind]
	if not offered.special and _player.player_state.owned_weapon(offered.kind) != null:
		return
	var pickup := ShooterWeaponPickup.new()
	pickup.weapon = offered
	pickup.add_to_group(&"shooter_weapon_pickups")
	pickup.position = RogueArena.tile_to_px(float(entry[0]), float(entry[1]))
	_world.add_child(pickup)
	_offered_pickups.append(pickup)
	_show_notice(GameText.f("新武器：%s（地上，按 E 拿起，之后一直持有）—— %s",
		[pickup.weapon.display_title(), GameText.t(WEAPON_TIPS.get(kind, ""))]))


## 清房时，这个房间送的常规武器还躺在地上的，自动放进武器栏（不换手上的武器），保证 Boss 前全部解锁。
func _collect_offered_weapons() -> Array[String]:
	var titles: Array[String] = []
	for pickup in _offered_pickups:
		if not is_instance_valid(pickup) or pickup.is_queued_for_deletion() or pickup.weapon == null:
			continue
		if not pickup.weapon.special and _player.grant_weapon(pickup.weapon):
			titles.append(pickup.weapon.title)
		pickup.queue_free()
	_offered_pickups.clear()
	return titles


## 清完房间后走近上方的裂缝，显出暗门。
func _reveal_branch() -> void:
	if not _rogue_arena.branch_hidden or _rogue_arena.branch_revealed:
		return
	if _player.global_position.distance_to(RogueArena.BRANCH_DOOR.get_center()) > BRANCH_REVEAL_DISTANCE:
		return
	_rogue_arena.branch_revealed = true
	_rogue_arena.queue_redraw()
	var branch: Dictionary = RogueRooms.ROOMS[RogueRooms.index_of(RogueRooms.BRANCH_ROOM)]
	_show_banner(GameText.f("发现暗门！通往%s（%s）。可选，里面随时能走",
		[GameText.t(branch["name"]), GameText.t(branch["group"])]), true)


## 清房奖励：教学房以外，在房间中央放三色颜料和一个回血，随后和其他掉落一起吸到玩家身上。
func _spawn_clear_reward() -> void:
	if _is_tutorial():
		return
	var center := RogueArena.ROOM.get_center()
	var amount := roundi(RogueSettings.value("clear_pigment"))
	if amount > 0:
		for index in range(ShooterColor.PIGMENTS.size()):
			_add_pigment_pickup(center + Vector2((index - 1) * 36.0, 0.0), ShooterColor.PIGMENTS[index],
				amount, ShooterPickup.Kind.PIGMENT)
	var heal := roundi(RogueSettings.value("clear_heal"))
	if heal > 0:
		_add_pigment_pickup(center + Vector2(0.0, 36.0), ShooterColor.Hue.WHITE, heal, ShooterPickup.Kind.HEALTH)


## 房间清空时，地上没捡的颜料和颜料桶按离玩家由近到远依次飞向玩家并被吸收。
func _attract_leftovers() -> void:
	var leftovers: Array[ShooterPickup] = []
	for node in _pickups.get_children():
		var pickup := node as ShooterPickup
		if pickup != null and not pickup.is_queued_for_deletion() and not pickup.is_attracting():
			leftovers.append(pickup)
	var origin := _player.global_position
	leftovers.sort_custom(func(a: ShooterPickup, b: ShooterPickup) -> bool:
		return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	for index in range(leftovers.size()):
		leftovers[index].attract(0.15 + minf(index * 0.05, 0.6))


func _is_campaign_final_room() -> bool:
	return endless_stage == 0 and _room["id"] == RogueRooms.FINAL_BOSS_ROOM


func _player_at_exit() -> bool:
	var reach := ShooterArena.BODY_RADIUS + 6.0
	return RogueArena.EXIT_DOOR.grow(reach).has_point(_player.global_position)


func _check_doors() -> void:
	if _leaving or _player.health <= 0.0:
		return
	if _player_at_exit():
		if not _exit_needs_reentry:
			_leave_room(false)
		return
	_exit_needs_reentry = false
	var reach := ShooterArena.BODY_RADIUS + 6.0
	if _rogue_arena.branch_open() and RogueArena.BRANCH_DOOR.grow(reach).has_point(_player.global_position):
		_leave_room(true)


## 走出房间后带着当前状态进入路线上的下一个房间，或进入岔路房间。
func _leave_room(branch: bool) -> void:
	_leaving = true
	carried_state = _capture_player_state()
	if endless_stage > 0:
		run_step += 1
		if run_step >= endless_rooms.size():
			endless_stage += 1
			_build_endless_stage()
			claimed_upgrade_rooms.clear()
		_load_room(RogueRooms.index_of(endless_rooms[run_step]["base_room_id"]), "carry")
		return
	if _victory_continued:
		prepare_endless_run()
		_load_room(room_index, "carry")
		return
	if branch:
		in_branch = true
		_load_room(RogueRooms.index_of(RogueRooms.BRANCH_ROOM), "carry")
		return
	## 宝库（4.5）：没打武器大师就出去，退回进来的那一关（第 4 关）；打过了出去才到下一关（v0.6.47 策划定的）。
	if in_branch and not _cleared:
		in_branch = false
		returning_from_branch = true
		_load_room(run_rooms[run_step], "carry")
		return
	if in_branch:
		branch_completed = true
	in_branch = false
	if run_step + 1 >= run_rooms.size():
		_show_victory()
		return
	run_step += 1
	_load_room(run_rooms[run_step], "carry")


func _show_victory() -> void:
	await _freeze_end_frame()
	var scene := load("res://scenes/victory_screen.tscn") as PackedScene
	_victory_overlay = scene.instantiate() as Control
	_victory_overlay.set("allow_endless", true)
	_victory_overlay.connect(&"continue_requested", _resume_after_victory)
	$HUD.add_child(_victory_overlay)


func _resume_after_victory() -> void:
	_victory_overlay.hide()
	_victory_overlay.queue_free()
	_victory_overlay = null
	_victory_continued = true
	_leaving = false
	_exit_needs_reentry = _player_at_exit()
	_rogue_arena.exit_open = true
	_show_banner(_endless_exit_hint(), true)
	set_process_input(true)
	_player.resume_input()
	get_tree().paused = false


func _endless_exit_hint() -> String:
	return GameText.t("先离开门口，再走进绿色出口开启无尽模式") if _exit_needs_reentry else GameText.t("走进右边的绿色出口开启无尽模式")


func _freeze_end_frame() -> void:
	set_process_input(false)
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame != null and not frame.is_empty():
			end_screen_frame = ImageTexture.create_from_image(frame)


func _open_end_screen() -> void:
	await _freeze_end_frame()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/victory_screen.tscn")


static func prepare_endless_run(seed: Variant = null, stage: int = 1) -> void:
	endless_stage = maxi(1, stage)
	endless_seed = randi() if seed == null else int(seed)
	in_branch = false
	claimed_upgrade_rooms.clear()
	_build_endless_stage()
	room_index = RogueRooms.index_of(endless_rooms[0]["base_room_id"])
	entry_state.clear()
	next_load = "carry"
	notice = ""


static func _build_endless_stage() -> void:
	run_step = 0
	endless_rooms = EndlessRooms.build_stage(endless_seed, endless_stage)


static func prepare_new_run() -> void:
	endless_stage = 0
	endless_seed = 0
	endless_rooms.clear()
	_new_run()
	room_index = run_rooms[0]
	next_load = "fresh"
	carried_state.clear()
	entry_state.clear()
	notice = ""


## 抽一条新路线：每一步从候选房间里随机选一个。存档点回到开头，遗落的武器清空。
static func _new_run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	run_rooms.clear()
	for options: Array in RogueRooms.RUN:
		run_rooms.append(RogueRooms.index_of(str(options[rng.randi_range(0, options.size() - 1)])))
	run_step = 0
	in_branch = false
	branch_completed = false
	returning_from_branch = false
	checkpoint_step = 0
	checkpoint_branch = false
	rolled_mid_boss = RogueRooms.MID_BOSS_CHOICES[rng.randi_range(0, RogueRooms.MID_BOSS_CHOICES.size() - 1)]
	mid_boss_override = RogueRooms.Encounter.NORMAL
	lost_weapons.clear()
	_restore_upgrade_progress({})
	checkpoint_upgrades = {}


## 菜单跳到某个房间时，把它放进路线里对应的一步（同一档的另一个房间会被替换）。
static func _place_in_run(index: int) -> void:
	var id: String = RogueRooms.ROOMS[index]["id"]
	if id == RogueRooms.BRANCH_ROOM:
		in_branch = true
		for step in range(run_rooms.size()):
			if RogueRooms.ROOMS[run_rooms[step]].get("branch", false):
				run_step = step
				return
		return
	in_branch = false
	for step in range(RogueRooms.RUN.size()):
		if id in RogueRooms.RUN[step]:
			run_step = step
			run_rooms[step] = index
			return


static func _checkpoint_room() -> int:
	if checkpoint_branch:
		return RogueRooms.index_of(RogueRooms.BRANCH_ROOM)
	return run_rooms[checkpoint_step]


func _route_text() -> String:
	if endless_stage > 0:
		return GameText.f("无尽第 %d 大关 · 第 %d/5 小关 · 种子 %d", [endless_stage, run_step + 1, endless_seed])
	var parts: Array[String] = []
	var saves: Array[String] = []
	for step in range(run_rooms.size()):
		var room: Dictionary = RogueRooms.ROOMS[run_rooms[step]]
		var id: String = room["id"]
		var part := id
		if step == run_step and not in_branch:
			part = "[%s]" % id
		if room.get("branch", false):
			part += GameText.f("（岔路 %s）", ("[S]" if in_branch else "S"))
		parts.append(part)
		if bool(RogueSettings.room_rules(id).get("checkpoint", false)):
			saves.append(id)
		if room.get("branch", false) and bool(RogueSettings.room_rules(RogueRooms.BRANCH_ROOM).get("checkpoint", false)):
			saves.append(RogueRooms.BRANCH_ROOM)
	return GameText.f("本局路线：%s → 通关\n存档点：%s    最近存档：%s    方括号为当前房间", [
		" → ".join(parts), GameText.t("、").join(saves), RogueRooms.ROOMS[_checkpoint_room()]["id"],
	])


func _track_lost_weapons() -> void:
	for entry: Array in _lost_pickups.duplicate():
		var record: Dictionary = entry[1]
		var valid := is_instance_valid(entry[0]) and not (entry[0] as Node).is_queued_for_deletion()
		var pickup: ShooterWeaponPickup = entry[0] if valid else null
		if pickup != null and pickup.lost and pickup.weapon != null and int(pickup.weapon.kind) == int(record["kind"]):
			continue
		var records: Array = lost_weapons.get(_room["id"], [])
		records.erase(record)
		if pickup != null:
			pickup.lost = false
		_lost_pickups.erase(entry)


func _update_spawn_status() -> void:
	if _status == null:
		return
	var wave_text := GameText.t("待开战")
	if _boss_encounter():
		wave_text = GameText.t("Boss 战")
	elif endless_stage > 0:
		wave_text = GameText.f("%d/%d 波", [maxi(_active_wave, 1), _max_wave])
	elif _active_wave >= 0:
		var started := 0
		for wave: int in _waves:
			if wave <= _active_wave:
				started += 1
		wave_text = GameText.f("%d/%d 波", [started, _waves.size()])
	if _cleared:
		wave_text += GameText.t(" · 已清空")
	_status.text = "%s · %s\n%s" % [_room_number(), GameText.t(_room["name"]), wave_text]


func _show_banner(text: String, stay := false) -> void:
	if _banner == null or text.is_empty():
		return
	_banner.text = text
	_banner.modulate.a = 1.0
	if _banner_tween != null:
		_banner_tween.kill()
	if stay:
		return
	_banner_tween = _banner.create_tween()
	_banner_tween.tween_interval(4.0)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.8)


func _show_notice(text: String) -> void:
	_notice.text = text
	_notice.modulate.a = 1.0
	if _notice_tween != null:
		_notice_tween.kill()
	_notice_tween = _notice.create_tween()
	_notice_tween.tween_interval(5.0)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.8)


func _update_shift_hint(delta: float) -> void:
	## 拿着彩虹枪时子弹自己变克制色，不再提示换色。
	if not shift_hint_enabled or _player.weapon.kind == ShooterWeapon.Kind.RAINBOW:
		_shift_label.hide()
		_wrong_color_time = 0.0
		return
	var nearest: ShooterEnemy
	var nearest_distance := SHIFT_HINT_RANGE * SHIFT_HINT_RANGE
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		if enemy == null or enemy.health <= 0.0 or enemy.combat_color == ShooterColor.Hue.WHITE:
			continue
		var distance := enemy.global_position.distance_squared_to(_player.global_position)
		if distance < nearest_distance:
			nearest = enemy
			nearest_distance = distance
	var wanted := -1
	var foe_color := ShooterColor.Hue.WHITE
	if nearest != null:
		foe_color = nearest.defense_hue_at(nearest.melee_hit_position(_player.global_position))
	if foe_color == ShooterColor.Hue.BLACK:
		wanted = ShooterColor.Hue.WHITE
	elif nearest != null:
		for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
			if (ShooterColor.relation(hue, foe_color) == ShooterColor.Relation.ADVANTAGE
					and _player.pigment_amount(hue) > 0.0):
				wanted = hue
	if wanted >= 0 and _player.combat_color != wanted:
		_wrong_color_time += delta
	else:
		_wrong_color_time = 0.0
	if _wrong_color_time < RogueSettings.value("shift_hint_delay"):
		_shift_label.hide()
		return
	if wanted == ShooterColor.Hue.WHITE:
		_shift_label.text = GameText.t("双击 左Shift 换成白色 · 白色打黑色不耗颜料")
	else:
		_shift_label.text = GameText.f("按 左Shift 换成%s色 · %s克%s", [
			ShooterColor.LABELS[wanted], ShooterColor.LABELS[wanted], ShooterColor.LABELS[foe_color],
		])
	_shift_label.modulate.a = 0.55 + 0.45 * absf(sin(_wrong_color_time * 5.0))
	_shift_label.show()


## 阵亡：带着特殊武器时，把它留在倒下的地方（常驻武器随存档点保留）；结束画面提示按 R 回到存档点。
func _finish() -> void:
	_shift_label.hide()
	if endless_stage > 0:
		_finished = true
		_leaving = true
		_open_end_screen.call_deferred()
		return
	var special: ShooterWeapon = _player.player_state.special_weapon
	if special != null:
		var id: String = _room["id"]
		if not lost_weapons.has(id):
			lost_weapons[id] = []
		(lost_weapons[id] as Array).append({"kind": int(special.kind), "pos": _player.global_position,
			"rainbow_ammo": _player.player_state.rainbow_ammo})
	super._finish()
	_update_defeat_text()


func _update_defeat_text() -> void:
	var save: Dictionary = RogueRooms.ROOMS[_checkpoint_room()]
	($HUD/EndScreen/Message/Title as Label).text = GameText.t("你倒下了")
	var line := GameText.f("按 R 回到存档点 %s %s · %s\n满血、按该房间设定的颜料重来，武器栏和强化回到存档点时的状态", [
		save["id"], GameText.t(save["group"]), GameText.t(save["name"])])
	var special := _player.player_state.special_weapon
	if special != null:
		line += GameText.f("\n%s留在了倒下的地方，再走到这个房间还能捡回来", special.display_title())
	($HUD/EndScreen/Message/Restart as Label).text = line


func _unhandled_input(event: InputEvent) -> void:
	if endless_stage == 0 and _finished and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		_respawn_at_checkpoint()


func _respawn_at_checkpoint() -> void:
	_restore_upgrade_progress(checkpoint_upgrades)
	run_step = checkpoint_step
	in_branch = checkpoint_branch
	notice = GameText.t("回到存档点，按默认状态重来")
	var index := _checkpoint_room()
	_load_room(index, "fresh")


func _start_new_run() -> void:
	prepare_new_run()
	notice = GameText.t("新的一局：路线已重新抽取")
	_load_room(run_rooms[0], "fresh")


func _input(event: InputEvent) -> void:
	if _choice_paused:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		var active := not get_tree().paused and not _finished and not _leaving
		var on_board := active and playfield_canvas_rect().has_point(event.position)
		_player.set_board_pointer(battle_pointer_position(event.position), on_board, event)
		if on_board and event is InputEventMouseButton and event.pressed:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_player.cycle_weapon_slots(-1)
				MOUSE_BUTTON_WHEEL_DOWN:
					_player.cycle_weapon_slots(1)
				_:
					return
			get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _settings_menu.visible:
		if not _settings_menu.close_spawn_choices():
			_settings_menu.hide()
			_open_test_menu()
	elif _menu.visible:
		if not _menu.close_encounter_choices():
			_open_menu()
	elif _rogue_pause_menu.visible:
		if not _rogue_pause_menu.close_popup():
			_close_menu()
	else:
		_open_menu()


func _open_menu() -> void:
	_menu.hide()
	get_tree().paused = true
	_rogue_pause_menu.open()


func _open_test_menu() -> void:
	if not _test_tools_enabled or _choice_paused:
		return
	get_tree().paused = true
	_rogue_pause_menu.hide()
	_menu.set_route(_route_text())
	_menu.open(room_index, shift_hint_enabled, god_mode, carry_enabled, mid_boss_override, endless_stage, endless_seed)


func _close_menu() -> void:
	_menu.hide()
	_settings_menu.hide()
	_rogue_pause_menu.hide()
	_player.resume_input()
	get_tree().paused = false


func _return_to_title() -> void:
	prepare_new_run()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")


func _kill_all_enemies() -> void:
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		if enemy != null and enemy.health > 0.0:
			enemy.take_damage(enemy.health)
	if _menu.visible:
		_close_menu()
	else:
		_settings_menu.show_message(GameText.t("已清掉场上敌人。"))


func _clear_drops() -> void:
	for node in _pickups.get_children():
		var pickup := node as ShooterPickup
		if pickup != null and pickup.kind == ShooterPickup.Kind.PIGMENT:
			pickup.queue_free()
	_settings_menu.show_message(GameText.t("已清除敌人掉落的颜料。"))


func _open_settings() -> void:
	if not _test_tools_enabled:
		return
	_menu.hide()
	_settings_menu.open_rogue(_experiment_settings, _status.text)


## 继续：玩家、武器、倍率、掉落和行为参数立即生效；肉鸽敌人数值和房间规则在重开房间后生效。
func _apply_settings(restart: bool) -> void:
	_experiment_settings = _settings_menu.read_settings()
	RogueSettings.state = _settings_menu.read_rogue()
	if restart:
		_load_room(room_index)
		return
	_player.apply_experiment_settings(_experiment_settings, false)
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		if enemy == null:
			continue
		enemy.experiment_settings = _experiment_settings
		var behavior := enemy.behavior as RogueEnemyBehavior
		if behavior != null:
			behavior.apply_parameters(_behavior_parameters(behavior.wander_radius, behavior.skills))
	_update_weapon_hud()
	_close_menu()
	_show_banner(GameText.t("设置已应用。敌人数值和房间规则在重开房间后生效"))


func _set_shift_hint(enabled: bool) -> void:
	shift_hint_enabled = enabled


func _start_endless_test(stage: int, seed: int) -> void:
	prepare_new_run()
	prepare_endless_run(seed, stage)
	run_weapons = REGULAR_WEAPONS.duplicate()
	_load_room(RogueRooms.index_of(endless_rooms[0]["base_room_id"]), "fresh")


func _restart_endless_room() -> void:
	_load_room(room_index)


## 房间菜单选房间（测试用）：选本房间等于重开（回到进入时的状态），选别的房间则带着当前状态
## 跳过去，并放进路线里对应的一步。阵亡后跳别的房间按房间设定开局。
func _choose_room(index: int) -> void:
	if index == room_index:
		_load_room(index)
		return
	_place_in_run(index)
	if _player.health > 0.0 and not _finished:
		carried_state = _capture_player_state()
		_load_room(index, "carry")
	else:
		_load_room(index, "fresh")


func _choose_encounter(encounter: int) -> void:
	if encounter != RogueRooms.Encounter.NORMAL and encounter not in RogueRooms.MID_BOSS_CHOICES:
		return
	mid_boss_override = encounter as RogueRooms.Encounter
	_choose_room(RogueRooms.index_of(RogueRooms.MID_BOSS_ROOM))


func _load_room(index: int, mode := "restart") -> void:
	if mode == "restart":
		_restore_upgrade_progress(_entry_upgrades)
	next_load = mode
	room_index = index
	get_tree().paused = false
	get_tree().reload_current_scene()
