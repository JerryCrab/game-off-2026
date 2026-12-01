extends Control
## 独立视觉基准。每个样本拥有自己的视口，实战脚本的呈现代码直接在样本里运行。

const ROUND := preload("res://scripts/round.gd")
const ROGUE_ROUND := preload("res://scripts/rogue_round.gd")
const ROOMS := preload("res://scripts/rogue_rooms.gd")
const PauseMenu := preload("res://scripts/rogue_pause_menu.gd")
const AbilityChoice := preload("res://scripts/rare_ability_choice.gd")
const MENU := preload("res://scripts/rogue_menu.gd")
const SETTINGS_MENU := preload("res://scripts/rogue_settings_menu.gd")
const MAIN := preload("res://scenes/main.tscn")
const PLAYER := preload("res://scenes/player.tscn")
const MELEE := preload("res://scenes/melee_enemy.tscn")
const RANGED := preload("res://scenes/ranged_enemy.tscn")
const WHITE := ShooterColor.Hue.WHITE
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE
const BLACK := ShooterColor.Hue.BLACK
const WEAPONS: Array[ShooterWeapon] = [
	preload("res://resources/weapons/knife.tres"), preload("res://resources/weapons/sword.tres"),
	preload("res://resources/weapons/pistol.tres"), preload("res://resources/weapons/automatic.tres"),
	preload("res://resources/weapons/shotgun.tres"), preload("res://resources/weapons/rainbow.tres"),
]
const UPGRADES: Array[ShooterUpgrade] = [
	preload("res://resources/upgrades/attack.tres"), preload("res://resources/upgrades/attack_rate.tres"),
	preload("res://resources/upgrades/move_speed.tres"),
]
static var PAGE_NAMES := [GameText.t("图标与掉落"), GameText.t("角色与 Boss"), GameText.t("攻击与弹幕"), GameText.t("场地与预警"), GameText.t("状态反馈"), GameText.t("战斗光照"), GameText.t("实战 HUD"), GameText.t("战斗音效")]
const LIGHTING_PAGE := 5
const HUD_PAGE := 6
const AUDIO_PAGE := 7
const CARD_SIZE := Vector2i(310, 143)
static var BOSS_TYPES := [
	[ROOMS.Encounter.TRIANGLE, "triangle", GameText.t("赤焰三角")],
	[ROOMS.Encounter.RING, "tide", GameText.t("潮汐圆环")],
	[ROOMS.Encounter.VINE, "vine", GameText.t("藤蔓方阵")],
	[ROOMS.Encounter.CORE, "core", GameText.t("虚色之核")],
]

var _tabs: TabContainer
var _animation_controls: HBoxContainer
var _animation_speed: OptionButton
var _animated_samples: Array[ShooterFighter] = []
var _pages: Array[Control] = []
var _content: Control
var _grid: GridContainer
var _hud_menu: Control
var _settings_menu: ShooterExperimentMenu
var _wheel: ShooterColorWheel
var _pause_menu: PauseMenu
var _ability_choice: AbilityChoice
var _weapon_wheel: ShooterWeaponWheel
var _result: Control
var _settings := ShooterExperimentSettings.new()


func _ready() -> void:
	get_window().content_scale_size = ShooterRogueHUD.DESIGN_SIZE
	var base := ColorRect.new()
	base.color = Color("#10171c")
	base.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(base)
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bar := HBoxContainer.new()
	bar.position = Vector2(30, 18)
	bar.add_theme_constant_override("separation", 20)
	add_child(bar)
	_label(bar, GameText.t("临时视觉展示关"), 24)
	_button(bar, GameText.t("重播本页"), func() -> void: _open_page(_tabs.current_tab))
	_label(bar, GameText.t("左右方向键切页 · 可纵向滚动 · Esc 关闭菜单或换色盘"), 15)
	_animation_controls = HBoxContainer.new()
	bar.add_child(_animation_controls)
	_animation_speed = OptionButton.new()
	for caption in [GameText.t("正常播放"), GameText.t("四分之一速"), GameText.t("暂停动画")]:
		_animation_speed.add_item(caption)
	_animation_controls.add_child(_animation_speed)
	_button(_animation_controls, GameText.t("下一帧"), _step_actor_animation)
	_tabs = TabContainer.new()
	add_child(_tabs)
	_tabs.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_tabs.offset_left = 24
	_tabs.offset_top = 62
	_tabs.offset_right = -24
	_tabs.offset_bottom = -22
	for title in PAGE_NAMES:
		var page := Control.new()
		page.name = title
		_tabs.add_child(page)
		_pages.append(page)
	_tabs.tab_changed.connect(_open_page)
	_open_page(0)


func _process(delta: float) -> void:
	if _animated_samples.is_empty() or _animation_speed.selected == 2:
		return
	var step := delta * (0.25 if _animation_speed.selected == 1 else 1.0)
	for actor in _animated_samples:
		actor.advance_body_animation(step)
		if actor is ShooterRogueVineBoss:
			actor.rotation = fposmod(actor.rotation + step * TAU / 12.0, TAU)


func _step_actor_animation() -> void:
	_animation_speed.select(2)
	for actor in _animated_samples:
		actor.step_body_animation()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if is_instance_valid(_wheel) and _wheel.visible:
			_wheel.close()
		elif is_instance_valid(_result) and _result.visible:
			_result.hide()
		elif is_instance_valid(_ability_choice) and _ability_choice.visible:
			_ability_choice.hide()
		elif is_instance_valid(_weapon_wheel) and _weapon_wheel.visible:
			_weapon_wheel.close()
		elif is_instance_valid(_pause_menu) and _pause_menu.visible:
			_pause_menu.hide()
		elif is_instance_valid(_settings_menu) and _settings_menu.visible:
			_settings_menu.hide()
		elif is_instance_valid(_hud_menu) and _hud_menu.visible:
			_hud_menu.hide()
		return
	var direction := int(event.is_action_pressed("ui_right")) - int(event.is_action_pressed("ui_left"))
	if direction != 0:
		_tabs.current_tab = posmod(_tabs.current_tab + direction, _pages.size())
		get_viewport().set_input_as_handled()


func _open_page(index: int) -> void:
	_animated_samples.clear()
	_animation_controls.visible = index == 1
	if is_instance_valid(_content):
		_content.get_parent().remove_child(_content)
		_content.queue_free()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pages[index].add_child(scroll)
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_content = scroll
	if index == LIGHTING_PAGE:
		_grid = null
		_build_lighting_comparison(scroll)
		return
	if index == HUD_PAGE:
		_grid = null
		_build_hud(scroll)
		return
	if index == AUDIO_PAGE:
		_grid = null
		_build_audio_page(scroll)
		return
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)
	match index:
		0: _build_icons()
		1: _build_actors()
		2: _build_attacks()
		3: _build_fields()
		4: _build_status()


func _label(parent: Node, caption: String, font_size := 16) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Node, caption: String, pressed: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(pressed)
	parent.add_child(button)


func _build_audio_page(scroll: ScrollContainer) -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	scroll.add_child(layout)
	_label(layout, GameText.t("点选按钮试听游戏内使用的音效"), 16)
	var playback := ShooterBattleAudio.new()
	playback.name = "PreviewAudio"
	layout.add_child(playback)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	layout.add_child(grid)
	for cue: ShooterBattleAudio.Cue in ShooterBattleAudio.CAPTIONS:
		var button := Button.new()
		button.name = "AudioCue%d" % cue
		button.text = GameText.t(ShooterBattleAudio.CAPTIONS[cue])
		button.custom_minimum_size = Vector2(240, 52)
		button.pressed.connect(playback.play_cue.bind(cue))
		grid.add_child(button)


func _viewport(parent: Node, extent: Vector2i, display_size: Vector2) -> SubViewport:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = display_size
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	var viewport := SubViewport.new()
	viewport.size = extent
	viewport.world_2d = World2D.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	picture.add_child(viewport)
	picture.texture = viewport.get_texture()
	return viewport


func _card(caption: String, extent := CARD_SIZE) -> SubViewport:
	var panel := PanelContainer.new()
	_grid.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	_label(stack, caption).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return _viewport(stack, extent, CARD_SIZE)


func _fixture(parent: Node, node: Node2D, at: Vector2) -> void:
	node.position = at
	parent.add_child(node)
	node.set_physics_process(false)
	node.set_process(false)
	if _tabs.current_tab == 1 and (node is ShooterEnemy or node is ShooterRogueBossBubble):
		_animated_samples.append(node as ShooterFighter)


func _player(parent: Node, at: Vector2, hue: ShooterColor.Hue) -> ShooterPlayer:
	var player := PLAYER.instantiate() as ShooterPlayer
	player.pigment_experiment = true
	player.external_pointer = true
	_fixture(parent, player, at)
	player.apply_experiment_settings(_settings, true)
	for index in 3:
		player._set_pigment(ShooterColor.PIGMENTS[index], player.pigment_limit(ShooterColor.PIGMENTS[index]) * [0.82, 0.45, 0.67][index])
	player.combat_color = hue
	return player


func _enemy(parent: Node, at: Vector2, hue: ShooterColor.Hue, ranged := false, pigment := true) -> ShooterEnemy:
	var enemy := (RANGED if ranged else MELEE).instantiate() as ShooterEnemy
	enemy.pigment_experiment = pigment
	enemy.combat_color = hue
	_fixture(parent, enemy, at)
	return enemy


func _boss(parent: Node, at: Vector2, kind: int, target: ShooterPlayer) -> ShooterRogueBoss:
	var boss: ShooterRogueBoss
	match kind:
		ROOMS.Encounter.VINE: boss = ShooterRogueVineBoss.new()
		ROOMS.Encounter.CORE: boss = ShooterRogueCoreBoss.new()
		_: boss = ShooterRogueBoss.new()
	for spec in BOSS_TYPES:
		if spec[0] == kind:
			boss.settings = ShooterRogueBossTuning.defaults()[spec[1]]
	boss.variant = kind
	boss.target = target
	boss.experiment_settings = _settings
	boss.attack_root = Node2D.new()
	parent.add_child(boss.attack_root)
	_fixture(parent, boss, at)
	return boss


func _pickup(parent: Node, at: Vector2, kind: ShooterPickup.Kind, hue := RED) -> ShooterPickup:
	var pickup := ShooterPickup.new()
	pickup.kind = kind
	pickup.pigment_color = hue
	_fixture(parent, pickup, at)
	return pickup


func _build_icons() -> void:
	_showcase_upgrades(ROGUE_ROUND.DEFAULT_UPGRADE_POOL, GameText.t("普通强化"))
	_showcase_upgrades(ROGUE_ROUND.DEFAULT_RARE_POOL, GameText.t("稀有强化"))
	for weapon in WEAPONS:
		var stage := _card(weapon.display_title())
		var pickup := ShooterWeaponPickup.new()
		pickup.weapon = weapon
		_fixture(stage, pickup, Vector2(155, 68))
	var lost := ShooterWeaponPickup.new()
	lost.weapon = WEAPONS[3]
	lost.lost = true
	_fixture(_card(GameText.t("遗落武器 · 金框")), lost, Vector2(155, 68))
	var nearby := ShooterWeaponPickup.new()
	nearby.weapon = WEAPONS[1]
	_fixture(_card(GameText.t("可交换武器")), nearby, Vector2(155, 68))
	var drops := _card(GameText.t("回血与金币"))
	_pickup(drops, Vector2(115, 70), ShooterPickup.Kind.HEALTH)
	_pickup(drops, Vector2(195, 70), ShooterPickup.Kind.COIN)
	var pigments := _card(GameText.t("三色颜料和颜料桶"))
	for index in 3:
		var hue := ShooterColor.PIGMENTS[index]
		_pickup(pigments, Vector2(85 + index * 70, 49), ShooterPickup.Kind.PIGMENT, hue)
		_pickup(pigments, Vector2(85 + index * 70, 98), ShooterPickup.Kind.PIGMENT_BARREL, hue)
	var skills := _card(GameText.t("特殊指示 · 冲刺箭头 / 变色三点"))
	_skill(_enemy(skills, Vector2(105, 80), RED), ShooterEnemyBehavior.State.CHASE)
	_skill(_enemy(skills, Vector2(214, 80), BLUE, true), ShooterEnemyBehavior.State.CHASE)


func _showcase_upgrades(pool: Array[ShooterUpgrade], category: String) -> void:
	for upgrade in pool:
		var stage := _card("%s · %s" % [upgrade.display_title(), category])
		var reward := ShooterUpgradePickup.new()
		reward.name = String(upgrade.id)
		reward.upgrade = upgrade
		_fixture(stage, reward, Vector2(155, 65))


func _build_actors() -> void:
	var players := _card(GameText.t("玩家光晕 · 白 / 红 / 绿 / 蓝"))
	var melee := _card(GameText.t("颜料实验与肉鸽 · 近战"))
	var ranged := _card(GameText.t("颜料实验与肉鸽 · 远程"))
	_enemy(_card(GameText.t("基础对照 · 近战菱形")), Vector2(155, 73), RED, false, false)
	var hues: Array[ShooterColor.Hue] = [WHITE, RED, GREEN, BLUE, BLACK]
	for index in hues.size():
		var hue := hues[index]
		var at := Vector2(45 + index * 55, 75)
		if hue != BLACK:
			var player := _player(players, Vector2(53 + index * 68, 75), hue)
			var glow := func(elapsed: float) -> void:
				player._body_glow_time = elapsed
				player.queue_redraw()
			player.create_tween().set_loops().tween_method(glow, 0.0, player.BODY_GLOW_CYCLE, player.BODY_GLOW_CYCLE)
		_enemy(melee, at, hue)
		_enemy(ranged, at, hue, true)
	for id in ROOMS.TYPES:
		var spec: Dictionary = ROOMS.TYPES[id]
		var stage := _card("%s · %s" % [id, GameText.t(spec["name"])])
		var hue := BLACK if id in ["M07", "E02"] else (WHITE if id in ["T01", "M01"] else GREEN)
		var enemy := _enemy(stage, Vector2(155, 77), hue, spec["ranged"])
		enemy.elite = spec.get("elite", false)
		enemy.scale = Vector2.ONE * float(spec.get("size", 1.0))
	for spec in BOSS_TYPES:
		var stage := _card(spec[2])
		_boss(stage, Vector2(155, 74), spec[0], _hidden_target(stage))
	var tide_stage := _card(GameText.t("潮汐圆环 · 二阶段"))
	_boss(tide_stage, Vector2(155, 76), ROOMS.Encounter.RING, _hidden_target(tide_stage)).phase = 2
	var core_stage := _card(GameText.t("虚色之核 · 三色镀层"))
	for index in 3:
		var core := _boss(core_stage, Vector2(55 + 100 * index, 74), ROOMS.Encounter.CORE, _hidden_target(core_stage))
		core.combat_color = ShooterColor.PIGMENTS[index]
	var bubble_stage := _card(GameText.t("追踪泡泡 · 本体帧"))
	_fixture(bubble_stage, ShooterRogueBossBubble.new(), Vector2(155, 74))


func _hidden_target(parent: Node, at := Vector2(20, 128)) -> ShooterPlayer:
	var target := _player(parent, at, WHITE)
	target.hide()
	target.collision_layer = 0
	return target


func _skill(enemy: ShooterEnemy, state: ShooterEnemyBehavior.State) -> void:
	var parameters := ShooterEnemyBehavior.Parameters.new()
	parameters.dash.enabled = true
	parameters.recolor.enabled = true
	enemy.behavior = ShooterEnemyBehavior.new(ShooterEnemyBehavior.Preset.MELEE_CHASE, parameters, enemy.position)
	enemy.behavior.state = state
	if state in [ShooterEnemyBehavior.State.DASH_CHARGE, ShooterEnemyBehavior.State.RECOLOR_CHARGE]:
		enemy.behavior.charge_duration = 1.0
		enemy.behavior.time_left = 0.62


func _shot(parent: Node, at: Vector2, direction: Vector2, hue: ShooterColor.Hue, friendly := false, rainbow := false) -> ShooterProjectile:
	var shot := ShooterProjectile.new()
	shot.direction = direction
	shot.from_player = friendly
	shot.combat_color = hue
	shot.rainbow = rainbow
	_fixture(parent, shot, at)
	return shot


func _build_attacks() -> void:
	var shots := _card(GameText.t("玩家弹道 · 四色与彩虹枪"))
	for index in 5:
		_shot(shots, Vector2(52 + index * 51, 75), Vector2.RIGHT,
			[WHITE, RED, GREEN, BLUE, WHITE][index], true, index == 4)
	var hostile := _card(GameText.t("敌弹 · 五色轮廓"))
	for index in 5:
		_shot(hostile, Vector2(52 + index * 51, 75), Vector2.RIGHT, [WHITE, RED, GREEN, BLUE, BLACK][index])
	var swing := _card(GameText.t("小刀与剑 · 扇形近战"))
	for index in 2:
		var fighter := _player(swing, Vector2(52 + index * 151, 82), [RED, BLUE][index])
		var weapon := WEAPONS[index]
		fighter._swing(0.0, fighter.combat_color, weapon.reach * 0.53,
			deg_to_rad(weapon.sweep_degrees) * 0.5, weapon)
		fighter._swing_left = fighter.SWING_TIME * 0.85
	var stream := _card(GameText.t("手枪 / 自动枪 / 散弹 · 弹迹"))
	for row in 3:
		var center := Vector2(35, 30 + row * 40)
		for pellet in [1, 5, 6][row]:
			var direction := Vector2.RIGHT.rotated((pellet - 2.5) * 0.07 if row == 2 else 0.0)
			_shot(stream, center + direction * (125.0 if row == 2 else 38.0 + pellet * 38), direction, [WHITE, BLUE, RED][row], true)
	_ring_card(GameText.t("火焰环 · 缺口与双色双环"), true)
	_ring_card(GameText.t("虚色之核转场 · 三色连续密环"), false)
	var fans := _card(GameText.t("种子扇 / 虚色之核扇形"))
	for wave in 2:
		for index in 7:
			var aim := Vector2.RIGHT.rotated((index - 3) * 0.155)
			_shot(fans, Vector2(50, 72) + aim * (71.0 + wave * 65.0), aim, [GREEN, RED][wave])
	var bubbles := _card(GameText.t("追踪泡泡 · 蓝色 / 破裂"))
	for index in 2:
		var bubble := ShooterRogueBossBubble.new()
		_fixture(bubbles, bubble, Vector2(108 + index * 92, 72))
		if index == 1:
			bubble._burst_left = bubble.BURST_DURATION * 0.68
	var skills := _card(GameText.t("小怪冲刺尾迹与变色扩散 · 循环"))
	var effects := ShooterEnemySkillEffects.new()
	skills.add_child(effects)
	var timer := Timer.new()
	timer.wait_time = 0.95
	timer.autostart = true
	skills.add_child(timer)
	var play := func() -> void:
		effects.add_dash_travel(Vector2(34, 76), Vector2(130, 76))
		effects.add_recolor(Vector2(220, 76), GREEN)
	timer.timeout.connect(play)
	play.call()
	var sweep := _card(GameText.t("藤蔓横扫 · 剑的宽弧素材"))
	var vine := _boss(sweep, Vector2(81, 73), ROOMS.Encounter.VINE, _hidden_target(sweep))
	vine.settings["sweep_range"] = 108.0
	vine._sweep_flash_left = vine.SWEEP_FLASH_TIME * 0.75
	_death_sample(GameText.t("小怪死亡飞溅 · 绿 / 黑"), [[GREEN], [BLACK]], 1.0)
	_death_sample(GameText.t("Boss 死亡飞溅 · 赤焰三角"), [[RED, BLUE]], 2.8)


func _death_sample(caption: String, palettes: Array, strength: float) -> void:
	var stage := Node2D.new()
	_card(caption).add_child(stage)
	var timer := Timer.new()
	timer.wait_time = 1.25
	timer.autostart = true
	stage.add_child(timer)
	var play := func() -> void:
		for index in palettes.size():
			var hues: Array[ShooterColor.Hue] = []
			hues.assign(palettes[index])
			var center := Vector2(CARD_SIZE.x * (index + 0.8) / (palettes.size() + 1.0), CARD_SIZE.y * 0.5)
			ShooterDeathBurst.spawn(stage, center, center - Vector2(36, 0), hues, strength)
	timer.timeout.connect(play)
	play.call()


func _ring_card(caption: String, gap: bool) -> void:
	var stage := _card(caption)
	for index in (2 if gap else 3):
		var hue: ShooterColor.Hue = [RED, BLUE, GREEN][index]
		for angle_index in (20 if gap else 24):
			var angle := angle_index * TAU / (20.0 if gap else 24.0)
			if gap and angle_index in [0, 1, 19]:
				continue
			var aim := Vector2.from_angle(angle)
			_shot(stage, Vector2(155, 72) + aim * (26.0 + index * 18.0), aim, hue)


func _field(parent: Node, kind: ShooterRogueBossField.Kind, at: Vector2, hue: ShooterColor.Hue, pending: bool) -> ShooterRogueBossField:
	var field := ShooterRogueBossField.new()
	field.kind = kind
	field.hue = hue
	field.warning = 1.0 if pending else 0.0
	field.radius = 28.0
	field.core_radius = 14.0
	field.lifetime = 3.0
	field.projectile_origin = at - Vector2(55, 0)
	_fixture(parent, field, at)
	if pending:
		field._warning_left = 0.48
	return field


func _beam(stage: Node, start: Vector2, end: Vector2, hue: ShooterColor.Hue, pending: bool, solid := false) -> void:
	var beam := ShooterRogueVineField.new()
	beam.hue = hue
	beam.start = start
	beam.end = end
	beam.radius = 9.0 if solid else 3.0
	beam.warning_left = 0.55 if pending else 0.0
	beam.active_left = 2.0
	beam.blocks_player = solid
	_fixture(stage, beam, Vector2.ZERO)


func _build_fields() -> void:
	var warning := _card(GameText.t("刷怪预警 · 白 / 红 / 绿 / 蓝 / 黑"))
	var warning_arena := RogueArena.new()
	warning_arena.position = -RogueArena.ROOM.position
	warning.add_child(warning_arena)
	warning_arena.build_room([], [], false)
	var points: Array[Vector2] = []
	for index in ShooterColor.PALETTE.size():
		points.append(RogueArena.ROOM.position + Vector2(47.0 + index * 54.0, 72.0))
	warning_arena.set_spawn_marks(points, ShooterColor.PALETTE)
	var fire := _card(GameText.t("飞行火球预警 / 地火 / 虚色火痕"))
	_field(fire, ShooterRogueBossField.Kind.FIRE, Vector2(83, 96), RED, true)
	_field(fire, ShooterRogueBossField.Kind.FIRE, Vector2(157, 94), BLUE, false)
	_field(fire, ShooterRogueBossField.Kind.FIRE, Vector2(254, 88), GREEN, false).radius = 41.0
	var vortices := _card(GameText.t("蓝色漩涡 · 预警与深浅渐变"))
	_field(vortices, ShooterRogueBossField.Kind.VORTEX, Vector2(86, 72), BLUE, true).radius = 43.0
	var vortex := _field(vortices, ShooterRogueBossField.Kind.VORTEX, Vector2(224, 72), BLUE, false)
	vortex.radius = 53.0
	var spin := func(time: float) -> void:
		vortex._remaining = time
		vortex.queue_redraw()
	vortex.create_tween().set_loops().tween_method(spin, TAU / 3.0, 0.0, TAU / 3.0)
	for axis in 2:
		var water := _card([GameText.t("竖向水墙 · 缺口与预警"), GameText.t("横向水墙 · 缺口与激活")][axis], Vector2i(1024, 720))
		var field := _field(water, ShooterRogueBossField.Kind.WATER, Vector2.ZERO, BLUE, axis == 0)
		field.wall_axis = axis
		field.gap_center = RogueArena.ROOM.get_center()[1 - axis]
		field.radius = 105.0
		field._wall_position = 330.0
		var flow_time := field.WATER_FRAME_COUNT * field.WATER_FRAME_TIME
		var flow := func(elapsed: float) -> void:
			field._remaining = field.lifetime - elapsed
			field.queue_redraw()
		field.create_tween().set_loops().tween_method(flow, 0.0, flow_time, flow_time)
	var vines := _card(GameText.t("藤蔓穿刺 · 红 / 绿 / 虚线预警"))
	_beam(vines, Vector2(6, 24), Vector2(304, 40), RED, false, true)
	_beam(vines, Vector2(6, 80), Vector2(304, 64), GREEN, false, true)
	_beam(vines, Vector2(6, 112), Vector2(304, 112), RED, true, true)
	var lasers := _card(GameText.t("方阵细激光 · 绿预警 / 红激活"))
	_beam(lasers, Vector2(18, 46), Vector2(290, 46), GREEN, true)
	_beam(lasers, Vector2(18, 99), Vector2(290, 99), RED, false)
	var emitter := _card(GameText.t("藤蔓方阵 · 激光发射点高亮"))
	var vine := _boss(emitter, Vector2(88, 72), ROOMS.Encounter.VINE, _hidden_target(emitter))
	vine.state = ShooterRogueBoss.State.LASER_FIRE
	vine.active_move = ShooterRogueBoss.Move.LASER
	vine._laser_cell = 5
	_beam(emitter, Vector2(132, 72), Vector2(302, 72), RED, false)
	var barrage := _card(GameText.t("虚色之核转场 · 三色旋转激光"))
	var center := Vector2(155, 71)
	var rays := Node2D.new()
	rays.position = center
	barrage.add_child(rays)
	for index in 3:
		var direction := Vector2.from_angle(TAU * index / 3.0 - PI * 0.5)
		_beam(rays, Vector2.ZERO, direction * 63.0, ShooterColor.PIGMENTS[index], false)
	var turn := rays.create_tween().set_loops()
	turn.tween_property(rays, "rotation", PI, 2.6)
	turn.tween_property(rays, "rotation", 0.0, 2.6)
	_preview_transition(_boss(barrage, center, ROOMS.Encounter.CORE, _hidden_target(barrage)))
	var rush := _card(GameText.t("赤焰三角 · 冲撞路径预警"))
	var triangle := _boss(rush, Vector2(61, 78), ROOMS.Encounter.TRIANGLE, _hidden_target(rush))
	triangle._dash_length = 205.0
	_warn(triangle, ShooterRogueBoss.Move.DASH)
	var ring := _card(GameText.t("赤焰三角 · 火焰环缺口预警"))
	_warn(_boss(ring, Vector2(145, 79), ROOMS.Encounter.TRIANGLE, _hidden_target(ring)), ShooterRogueBoss.Move.FIRE_RING)
	var bubble := _card(GameText.t("潮汐圆环 · 泡泡生成位置"))
	var tide := _boss(bubble, Vector2(155, 71), ROOMS.Encounter.RING, _hidden_target(bubble))
	tide.warning_hue = BLUE
	_warn(tide, ShooterRogueBoss.Move.BUBBLES)
	var stun := _card(GameText.t("虚色之核 · 冲撞预警"))
	var core := _boss(stun, Vector2(51, 79), ROOMS.Encounter.CORE, _hidden_target(stun))
	core.combat_color = RED
	_warn(core, ShooterRogueBoss.Move.DASH)
	for index in 3:
		var stage := _card([GameText.t("场地 · 地板、掩体纹理及锁定出口"), GameText.t("场地 · 暗门、开放出口和刷怪标记"), GameText.t("对照场地 · 色区与障碍物")][index], Vector2i(1024, 720))
		if index == 2:
			stage.add_child(ShooterArena.new())
		else:
			_arena_preview(stage, index == 1)


func _warn(boss: ShooterRogueBoss, move: ShooterRogueBoss.Move) -> void:
	boss.state = ShooterRogueBoss.State.WARNING
	boss.active_move = move
	boss._warning_duration = 1.0
	boss.time_left = 0.65


func _arena_preview(stage: Node, open: bool) -> RogueArena:
	var arena := RogueArena.new()
	stage.add_child(arena)
	arena.build_room(ROOMS.LAYOUT_A, [[3, 13, GameText.t("补给")]], true, not open)
	arena.exit_open = open
	if open:
		arena.set_spawn_marks([Vector2(748, 168), Vector2(850, 340), Vector2(746, 550)],
			[ShooterColor.PALETTE[RED], ShooterColor.PALETTE[GREEN], ShooterColor.PALETTE[BLUE]])
	return arena


func _build_lighting_comparison(scroll: ScrollContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	scroll.add_child(row)
	_lighting_sample(row, GameText.t("原始照明"), false)
	_lighting_sample(row, GameText.t("战斗光照"), true)


func _lighting_sample(parent: Node, caption: String, enabled: bool) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	_label(stack, caption, 19).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stage := _viewport(stack, Vector2i(1024, 720), Vector2(654, 460))
	stage.disable_3d = true
	var world := Node2D.new()
	world.name = "World"
	stage.add_child(world)
	var arena := _arena_preview(world, true)
	arena.name = "Arena"
	var player := _player(world, Vector2(270, 278), BLUE)
	player.name = "Player"
	var enemies := _lighting_group(world, "Enemies")
	for index in 5:
		var enemy := _enemy(enemies, Vector2(188 + index * 142, 188),
			[WHITE, RED, GREEN, BLUE, BLACK][index], index % 2 == 0)
		enemy.elite = index == 4
	_boss(enemies, Vector2(680, 443), ROOMS.Encounter.TRIANGLE, player)
	var projectiles := _lighting_group(world, "Projectiles")
	for ring in 3:
		for index in 32:
			var aim := Vector2.from_angle(TAU * (index + ring * 0.3) / 32.0)
			_shot(projectiles, Vector2(680, 443) + aim * (105 + ring * 48), aim,
				ShooterColor.PIGMENTS[(index + ring) % 3])
	for index in 5:
		_shot(projectiles, Vector2(335 + 44 * index, 270 + 12 * index), Vector2.RIGHT,
			[WHITE, RED, GREEN, BLUE, BLACK][index], true)
	var pickups := _lighting_group(world, "Pickups")
	for index in 3:
		var hue: ShooterColor.Hue = ShooterColor.PIGMENTS[index]
		_pickup(pickups, Vector2(162 + index * 60, 475), ShooterPickup.Kind.PIGMENT, hue)
		_pickup(pickups, Vector2(162 + index * 60, 542), ShooterPickup.Kind.PIGMENT_BARREL, hue)
	var weapon_pickup := ShooterWeaponPickup.new()
	weapon_pickup.weapon = WEAPONS[2]
	_fixture(pickups, weapon_pickup, Vector2(221, 610))
	var upgrade_pickup := ShooterUpgradePickup.new()
	upgrade_pickup.upgrade = UPGRADES[0]
	_fixture(pickups, upgrade_pickup, Vector2(365, 610))
	_pickup(pickups, Vector2(453, 610), ShooterPickup.Kind.HEALTH)
	_pickup(pickups, Vector2(515, 610), ShooterPickup.Kind.COIN)
	if enabled:
		var lighting := ShooterBattleLighting.new()
		lighting.name = "BattleLighting"
		world.add_child(lighting)
		arena.set_lighting_enabled(true)
		var preset := OptionButton.new()
		preset.name = "LightingPreset"
		for title in [GameText.t("标准亮度"), GameText.t("较亮"), GameText.t("较暗"), GameText.t("关闭光照")]:
			preset.add_item(title)
		preset.item_selected.connect(_preview_lighting_preset.bind(arena, lighting))
		stack.add_child(preset)


func _preview_lighting_preset(index: int, arena: RogueArena, lighting: ShooterBattleLighting) -> void:
	var enabled := index != 3
	arena.set_lighting_enabled(enabled)
	lighting.set_lighting_enabled(enabled)
	lighting.ambient_color = [Color(0.56, 0.58, 0.62), Color(0.70, 0.72, 0.75),
		Color(0.40, 0.42, 0.45), Color.WHITE][index]


func _lighting_group(world: Node, group_name: String) -> Node2D:
	var group := Node2D.new()
	group.name = group_name
	world.add_child(group)
	return group


func _build_status() -> void:
	var break_stage := _card(GameText.t("玩家 · 破韧环 / 硬直 / 虚弱"))
	var broken := _player(break_stage, Vector2(155, 88), WHITE)
	broken._break_color = RED
	broken._break_origin = broken.global_position
	broken._break_ring_left = 0.36
	broken.player_state.weakness_left = 2.1
	broken.player_state.stagger_left = 0.3
	var splash := _player(_card(GameText.t("玩家 · 溅色锁色")), Vector2(155, 88), GREEN)
	splash.player_state.splash_left = 1.2
	var switch := _player(_card(GameText.t("玩家 · 换色扩散与冷却")), Vector2(155, 76), WHITE)
	switch._switch_to(BLUE, true)
	switch._color_flash_left = switch.COLOR_FLASH_TIME * 0.65
	var trail := _player(_card(GameText.t("玩家 · 拖尾与吸收光环")), Vector2(190, 76), RED)
	trail.absorb_flash(GREEN)
	trail._absorb_left = 0.18
	trail._trail_points = PackedVector2Array([Vector2(104, 87), Vector2(123, 86), Vector2(145, 81), Vector2(170, 77)])
	trail._trail_ages = PackedFloat32Array([0.16, 0.12, 0.08, 0.04])
	trail._trail_hues = [RED, RED, RED, RED]
	var attracted := _pickup(_card(GameText.t("颜料吸附 · 提升环与轨迹")), Vector2(180, 76), ShooterPickup.Kind.PIGMENT, BLUE)
	attracted._attract_time = 0.1
	attracted._attract_delay = 0.0
	attracted._attract_trail = PackedVector2Array([Vector2(179, 79), Vector2(162, 83), Vector2(144, 95), Vector2(119, 104)])
	var charge := _player(_card(GameText.t("玩家 · 剑的攻击前摇")), Vector2(104, 76), BLUE)
	charge._winding_weapon = WEAPONS[1].duplicate() as ShooterWeapon
	charge._winding_weapon.reach = 78.0
	charge._weapon_windup = 0.16
	var player_flash := _player(_card(GameText.t("玩家 · 受伤闪白 / 免疫 / 顶住")), Vector2(155, 77), RED)
	player_flash.hit_flash = 0.1
	player_flash.immune_flash = 0.2
	player_flash.brace_flash = 0.2
	var normal := _card(GameText.t("敌人 · 近战弧与远程瞄准"))
	for index in 2:
		var foe := _enemy(normal, Vector2(50 + index * 155, 92), [RED, BLUE][index], index == 1)
		foe.attack_range = 56
		foe._windup_duration = 1.0
		foe._windup_left = 0.62
	var casting := _card(GameText.t("敌人 · 冲刺蓄力与变色蓄力"))
	_skill(_enemy(casting, Vector2(103, 85), RED), ShooterEnemyBehavior.State.DASH_CHARGE)
	_skill(_enemy(casting, Vector2(210, 85), GREEN, true), ShooterEnemyBehavior.State.RECOLOR_CHARGE)
	var stuns := _card(GameText.t("敌人 · 晕厥 / 减速 / 停顿"))
	_skill(_enemy(stuns, Vector2(65, 80), RED), ShooterEnemyBehavior.State.STUN)
	_enemy(stuns, Vector2(155, 80), BLUE)._slow_left = 0.8
	_enemy(stuns, Vector2(245, 80), GREEN)._stun_left = 0.18
	var enemy_flash := _card(GameText.t("敌人 · 血条、闪白、免疫、顶住"))
	for index in 2:
		var enemy := _enemy(enemy_flash, Vector2(103 + index * 104, 80), [RED, BLUE][index])
		enemy.health = enemy.max_health * 0.55
		if index == 0:
			enemy.hit_flash = 0.1
			enemy.brace_flash = 0.18
		else:
			enemy.immune_flash = 0.25
	var related := _card(GameText.t("克制背光 · 同色浅光 / 黑光 / 无"))
	_fixture(related, RogueArena.new(), Vector2(-80, -125))
	var observer := _hidden_target(related)
	observer.combat_color = RED
	var foe_colors: Array[ShooterColor.Hue] = [GREEN, BLUE, RED, WHITE, BLACK]
	for index in foe_colors.size():
		var foe := _enemy(related, Vector2(43 + index * 56, 72), foe_colors[index], index == 1)
		foe.target = observer
	var numbers := _card(GameText.t("伤害跳字 · 克制 / 平级 / 被克制"))
	for index in 3:
		var enemy_hue: ShooterColor.Hue = [GREEN, RED, BLUE][index]
		var at := Vector2(54 + index * 92, 92)
		_enemy(numbers, at, enemy_hue)
		var number := ROUND.make_damage_number([40.0, 20.0, 0.0][index], RED, enemy_hue)
		numbers.add_child(number)
		number.position = at - Vector2(number.get_combined_minimum_size().x * 0.5, 60)
	var wall := _card(GameText.t("赤焰三角和虚色之核 · 撞墙火星"))
	var triangle := _boss(wall, Vector2(60, 94), ROOMS.Encounter.TRIANGLE, _hidden_target(wall))
	triangle.state = ShooterRogueBoss.State.WALL_RECOVERY
	var core := _boss(wall, Vector2(209, 90), ROOMS.Encounter.CORE, _hidden_target(wall))
	for boss: ShooterRogueBoss in [triangle, core]:
		boss._record_wall_impact(boss.global_position + Vector2(60, 0), Vector2.LEFT)
		var sparks := func(elapsed: float) -> void:
			boss._wall_impact_left = maxf(0.0, boss.WALL_IMPACT_TIME - elapsed)
			boss.queue_redraw()
		boss.create_tween().set_loops().tween_method(sparks, 0.0, 1.4, 1.4)

	var transition := _card(GameText.t("赤焰三角和潮汐圆环 · 转阶段"))
	_preview_transition(_boss(transition, Vector2(77, 83), ROOMS.Encounter.TRIANGLE, _hidden_target(transition)))
	var tide := _boss(transition, Vector2(230, 77), ROOMS.Encounter.RING, _hidden_target(transition))
	tide.phase = 2
	_preview_transition(tide)
	var vine_stage := _card(GameText.t("藤蔓方阵和虚色之核 · 转阶段"), Vector2i(385, 182))
	_preview_transition(_boss(vine_stage, Vector2(100, 94), ROOMS.Encounter.VINE, _hidden_target(vine_stage)))
	_preview_transition(_boss(vine_stage, Vector2(286, 94), ROOMS.Encounter.CORE, _hidden_target(vine_stage)))


func _preview_transition(boss: ShooterRogueBoss) -> void:
	boss.state = ShooterRogueBoss.State.TRANSITION
	var pulse := func(angle: float) -> void:
		boss._transition_light_phase = angle
		boss.queue_redraw()
	boss.create_tween().set_loops().tween_method(pulse, 0.0, TAU, 1.0 / 0.85)


func _build_hud(scroll: ScrollContainer) -> void:
	var stack := VBoxContainer.new()
	scroll.add_child(stack)
	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	var hud_view := Control.new()
	hud_view.custom_minimum_size = Vector2(1085, 647)
	stack.add_child(hud_view)
	var stage := Control.new()
	stage.size = Vector2(ShooterRogueHUD.DESIGN_SIZE)
	stage.scale = Vector2.ONE * 0.77
	hud_view.add_child(stage)
	var room := Node2D.new()
	room.position = ShooterRogueHUD.BOARD_POSITION - RogueArena.ROOM.position
	stage.add_child(room)
	_arena_preview(room, true)
	var player := _player(room, Vector2(266, 375), BLUE)
	player.health = 52.0
	player.weapon_inventory = true
	player.player_state.weapons.assign(WEAPONS.slice(0, 5))
	player.player_state.special_weapon = WEAPONS[5]
	player.player_state.rainbow_ammo = ShooterWeapon.RAINBOW_AMMO
	player.weapon = WEAPONS[4]
	player.player_state.weakness_left = 2.4
	player.player_state.push_left = 0.1
	for upgrade in UPGRADES:
		player.player_state.upgrades.grant(upgrade)
	_boss(room, Vector2(635, 390), ROOMS.Encounter.RING, player)
	var hud := ShooterRogueHUD.new()
	stage.add_child(hud)
	var route: Array[Dictionary] = [
		{"id": "1", "type": "tutorial"}, {"id": "2", "type": "combat"},
		{"id": "3", "type": "boss"}, {"id": "4", "type": "combat"},
		{"id": "5", "type": "boss"},
	]
	hud.set_route(route, 2)
	hud.room_label.text = GameText.t("第 3 关 · 双色 Boss\n1/1 波")
	hud.set_room_description(GameText.t("这是潮汐圆环 Boss 的关卡和阶段介绍"))
	hud.set_boss(GameText.t("潮汐圆环"), 231.0, 420.0, GameText.t("阶段 1"))
	hud.refresh_player(player)
	hud.refresh_upgrades(player.player_state.upgrades)
	var footer := ShooterRogueHUD.make_room_footer(stage)
	for caption in [GameText.t("接近武器按 E 交换"), GameText.t("Shift · 试试切换克制色"), GameText.t("到达存档点")]:
		var line := _label(footer, caption, ShooterRogueHUD.FOOTER_TEXT_SIZE)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.modulate = Color("#f2c14e")
	_button(buttons, GameText.t("换色轮盘"), func() -> void: _show_wheel(player))
	_button(buttons, GameText.t("武器轮盘"), func() -> void: _show_weapon_wheel(player))
	_button(buttons, GameText.t("Esc 暂停"), _show_room_menu)
	_button(buttons, GameText.t("测试配置"), _show_test_menu)
	_button(buttons, GameText.t("显示设置"), _show_display)
	_button(buttons, GameText.t("能力二选一"), _show_ability_choice)
	_button(buttons, GameText.t("结算提示"), _show_result)


func _show_wheel(player: ShooterPlayer) -> void:
	if not is_instance_valid(_wheel):
		_wheel = ShooterColorWheel.new()
		add_child(_wheel)
	_wheel.player = player
	_wheel.open()


func _show_weapon_wheel(player: ShooterPlayer) -> void:
	if not is_instance_valid(_weapon_wheel):
		_weapon_wheel = ShooterWeaponWheel.new()
		add_child(_weapon_wheel)
	_weapon_wheel.player = player
	_weapon_wheel.open(player.weapon_slots())


func _show_room_menu() -> void:
	if not is_instance_valid(_pause_menu):
		_pause_menu = PauseMenu.new()
		_pause_menu.visual_preview = true
		_pause_menu.z_index = 10
		add_child(_pause_menu)
		_pause_menu.resume_requested.connect(_pause_menu.hide)
		_pause_menu.title_requested.connect(_pause_menu.hide)
	_pause_menu.open()


func _show_test_menu() -> void:
	if not is_instance_valid(_hud_menu):
		_hud_menu = MENU.new()
		_hud_menu.upgrade_pool = UPGRADES
		_hud_menu.z_index = 10
		add_child(_hud_menu)
		_hud_menu.resume_requested.connect(func() -> void:
			_hud_menu.hide()
			_show_room_menu())
		_hud_menu.settings_requested.connect(_show_settings)
	_hud_menu.open(2, true, false, true, ROOMS.Encounter.NORMAL)
	_hud_menu.set_route(GameText.t("1 → 2 → [3] → 4（岔路 S）→ 5 → 通关"))


func _show_settings() -> void:
	if not is_instance_valid(_settings_menu):
		_settings_menu = SETTINGS_MENU.new()
		_settings_menu.z_index = 11
		add_child(_settings_menu)
		_settings_menu.apply_requested.connect(func(_restart: bool) -> void: _settings_menu.hide())
	_settings_menu.open_rogue(_settings, GameText.t("视觉展示 · 参数设置"))


func _show_display() -> void:
	_show_room_menu()
	_pause_menu.show_display()


func _show_ability_choice() -> void:
	if not is_instance_valid(_ability_choice):
		_ability_choice = AbilityChoice.new()
		_ability_choice.z_index = 12
		add_child(_ability_choice)
		_ability_choice.process_mode = Node.PROCESS_MODE_ALWAYS
		_ability_choice.chosen.connect(func(_upgrade: ShooterUpgrade) -> void: _ability_choice.hide())
	_ability_choice.open([UPGRADES[0], UPGRADES[1]], false)


func _show_result() -> void:
	if not is_instance_valid(_result):
		var template := MAIN.instantiate()
		_result = template.get_node("HUD/EndScreen").duplicate() as Control
		template.free()
		_result.z_index = 12
		add_child(_result)
		_result.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		(_result.get_node("Message/Title") as Label).text = GameText.t("你倒下了")
		(_result.get_node("Message/Restart") as Label).text = GameText.t("按 R 回到存档点\n按 Esc 关闭展示")
	_result.show()
