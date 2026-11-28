class_name ShooterRogueBossTuning
extends RefCounted

const NAMES := {"triangle": "赤焰三角", "tide": "潮汐圆环", "vine": "藤蔓方阵"}
# ID, menu label, default, minimum, maximum, step.
const COMMON := [
	["phase_time", "转阶段无敌（秒）", 1.5, 0.05, 10.0, 0.05],
	["recovery", "招式后摇（秒）", 0.8, 0.15, 10.0, 0.05],
	["cooldown", "招式冷却（秒）", 2.5, 0.0, 30.0, 0.05],
]
const TRIANGLE := [
	["health", "生命", 480.0, 1.0, 10000.0, 1.0],
	["walk_speed", "移动速度（px/s）", 125.0, 20.0, 800.0, 1.0],
	["dash_warning", "冲撞预警（秒）", 0.8, 0.05, 10.0, 0.05],
	["dash_speed", "冲撞速度（px/s）", 760.0, 40.0, 5000.0, 1.0],
	["dash_damage", "冲撞伤害", 24.0, 0.0, 1000.0, 1.0],
	["dash_push", "冲撞击退（px）", 44.0, 0.0, 500.0, 1.0],
	["wall_stun", "一阶段撞墙减速时长（秒）", 1.5, 0.05, 10.0, 0.05],
	["wall_speed_scale", "撞墙恢复移速倍率", 0.25, 0.05, 0.95, 0.05],
	["phase_two_wall_scale", "二阶段撞墙恢复时长倍率", 0.6, 0.05, 0.95, 0.05],
	["phase_two_cooldown_scale", "二阶段技能冷却倍率", 0.65, 0.05, 0.95, 0.05],
	["ring_warning", "火焰环各层预警（秒）", 0.75, 0.05, 10.0, 0.05],
	["ring_damage", "火焰弹伤害", 14.0, 0.0, 1000.0, 1.0],
	["ring_speed", "火焰弹速度（px/s）", 295.0, 20.0, 3000.0, 1.0],
	["ring_gap", "火焰环缺口（度）", 64.0, 30.0, 150.0, 1.0],
	["ring_count", "火焰环弹位数", 28.0, 8.0, 60.0, 1.0],
	["double_ring_interval", "双环间隔／第二环预警（秒）", 1.05, 0.15, 10.0, 0.05],
	["double_ring_offset", "双环缺口错开角度", 73.0, 10.0, 180.0, 1.0],
	["fire_warning", "火球飞行与落点预警（秒）", 0.85, 0.05, 10.0, 0.05],
	["double_fire_interval", "双波火球落点间隔（秒）", 0.65, 0.15, 10.0, 0.05],
	["fire_damage", "火球落地伤害", 10.0, 0.0, 1000.0, 1.0],
	["fire_radius", "火球和地火半径（px）", 34.0, 8.0, 140.0, 1.0],
	["fire_time", "地火存续（秒）", 3.0, 0.05, 15.0, 0.05],
	["fire_tick_damage", "单次地火伤害", 3.0, 0.0, 1000.0, 1.0],
	["fire_interval", "地火伤害间隔（秒）", 0.5, 0.05, 5.0, 0.05],
]
const TIDE := [
	["health", "生命", 440.0, 1.0, 10000.0, 1.0],
	["move_speed", "弹射速度（px/s）", 330.0, 20.0, 1200.0, 1.0],
	["contact_damage", "蓝色碰撞伤害", 14.0, 0.0, 1000.0, 1.0],
	["contact_interval", "碰撞伤害间隔（秒）", 0.65, 0.05, 5.0, 0.05],
	["phase_two_speed_scale", "二阶段弹射移速倍率", 1.35, 1.05, 3.0, 0.05],
	["phase_two_cooldown_scale", "二阶段技能冷却倍率", 0.6, 0.05, 0.95, 0.05],
	["double_cast_interval", "二阶段两波间隔（秒）", 0.65, 0.15, 10.0, 0.05],
	["water_warning", "水墙预警（秒）", 1.0, 0.05, 10.0, 0.05],
	["water_speed", "水墙速度（px/s）", 345.0, 40.0, 3000.0, 1.0],
	["water_damage", "水墙伤害", 20.0, 0.0, 1000.0, 1.0],
	["water_gap", "水墙缺口宽度（px）", 120.0, 52.0, 300.0, 1.0],
	["water_recovery", "水墙结束后摇（秒）", 1.5, 0.05, 10.0, 0.05],
	["bubble_warning", "泡泡预警（秒）", 0.65, 0.05, 10.0, 0.05],
	["bubble_count", "泡泡数量", 4.0, 1.0, 8.0, 1.0],
	["bubble_health", "泡泡生命", 8.0, 1.0, 500.0, 1.0],
	["bubble_speed", "泡泡速度（px/s）", 112.0, 20.0, 800.0, 1.0],
	["bubble_time", "泡泡存续（秒）", 8.0, 0.05, 30.0, 0.05],
	["bubble_damage", "泡泡爆裂伤害", 12.0, 0.0, 1000.0, 1.0],
	["vortex_warning", "漩涡预警（秒）", 0.8, 0.05, 10.0, 0.05],
	["vortex_radius", "漩涡牵引半径（px）", 90.0, 26.0, 300.0, 1.0],
	["vortex_core", "漩涡中心伤害半径（px，受外半径限制）", 22.0, 5.0, 180.0, 1.0],
	["vortex_speed", "漩涡牵引速度（px/s）", 145.0, 0.0, 900.0, 1.0],
	["vortex_time", "漩涡存续（秒）", 8.0, 0.05, 30.0, 0.05],
	["vortex_damage", "单次漩涡伤害", 5.0, 0.0, 1000.0, 1.0],
	["vortex_interval", "漩涡伤害间隔（秒）", 0.5, 0.05, 5.0, 0.05],
	["summon_count", "二阶段绿色近战目标数量", 4.0, 0.0, 8.0, 1.0],
	["summon_interval", "补员等待基准（秒，随机 ±25%）", 2.0, 0.2, 30.0, 0.05],
]
const VINE := [
	["health", "生命", 540.0, 1.0, 10000.0, 1.0],
	["rotation_speed", "方阵旋转速度（度/秒）", 12.0, 0.0, 60.0, 1.0],
	["phase_two_cooldown_scale", "二阶段技能冷却倍率", 0.65, 0.05, 0.95, 0.05],
	["double_cast_interval", "二阶段两色间隔（秒）", 0.65, 0.15, 10.0, 0.05],
	["vine_warning", "藤蔓预警（秒）", 1.0, 0.05, 10.0, 0.05],
	["vine_width", "藤蔓宽度（px）", 18.0, 4.0, 60.0, 1.0],
	["vine_time", "藤蔓存续（秒）", 8.0, 0.05, 30.0, 0.05],
	["vine_damage", "单次藤蔓接触伤害", 18.0, 0.0, 1000.0, 1.0],
	["vine_interval", "单条藤蔓接触伤害间隔（秒）", 0.75, 0.05, 10.0, 0.05],
	["seed_warning", "种子弹预警（秒）", 0.6, 0.05, 10.0, 0.05],
	["seed_count", "种子弹每波弹数", 5.0, 1.0, 18.0, 1.0],
	["seed_waves", "每种颜色的种子弹波数", 3.0, 2.0, 8.0, 1.0],
	["seed_interval", "同色种子弹波间隔（秒）", 0.3, 0.05, 5.0, 0.05],
	["seed_spread", "种子弹扇形全角（度）", 58.0, 8.0, 180.0, 1.0],
	["seed_speed", "种子弹速度（px/s）", 375.0, 20.0, 3000.0, 1.0],
	["seed_damage", "单颗种子弹伤害", 10.0, 0.0, 1000.0, 1.0],
	["sweep_warning", "横扫预警（秒）", 0.6, 0.05, 10.0, 0.05],
	["sweep_range", "横扫触发距离（px）", 150.0, 85.0, 280.0, 1.0],
	["sweep_angle", "横扫扇形全角（度）", 95.0, 25.0, 180.0, 1.0],
	["sweep_cooldown", "横扫冷却（秒）", 7.0, 0.0, 30.0, 0.05],
	["sweep_damage", "横扫伤害", 18.0, 0.0, 1000.0, 1.0],
	["sweep_push", "横扫击退（px）", 86.0, 0.0, 500.0, 1.0],
	["laser_warning", "激光预警（秒）", 0.75, 0.05, 10.0, 0.05],
	["laser_time", "激光持续（秒）", 0.22, 0.05, 3.0, 0.01],
	["laser_width", "激光宽度（px）", 8.0, 2.0, 30.0, 1.0],
	["laser_damage", "激光伤害", 22.0, 0.0, 1000.0, 1.0],
	["laser_cooldown", "激光冷却（秒）", 4.5, 0.0, 30.0, 0.05],
]


static func fields(id: String) -> Array:
	match id:
		"triangle":
			return COMMON + TRIANGLE
		"tide":
			return COMMON + TIDE
		"vine":
			return COMMON + VINE
	return []


static func defaults() -> Dictionary:
	var result := {}
	for id in NAMES:
		var values := {}
		for field: Array in fields(id):
			values[field[0]] = field[2]
		result[id] = values
	return result
