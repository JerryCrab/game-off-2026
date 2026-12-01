class_name ShooterRogueBossTuning
extends RefCounted

static var NAMES: Dictionary:
	get: return {"triangle": GameText.t("赤焰三角"), "tide": GameText.t("潮汐圆环"), "vine": GameText.t("藤蔓方阵"), "core": GameText.t("虚色之核"), "master": GameText.t("武器大师")}
# ID, menu label, default, minimum, maximum, step.
static var COMMON := [
	["phase_time", GameText.t("转阶段无敌（秒）"), 1.5, 0.05, 10.0, 0.05],
	["recovery", GameText.t("招式后摇（秒）"), 0.8, 0.15, 10.0, 0.05],
	["cooldown", GameText.t("招式冷却（秒）"), 2.5, 0.0, 30.0, 0.05],
]
static var TRIANGLE := [
	["health", GameText.t("生命"), 480.0, 1.0, 10000.0, 1.0],
	["walk_speed", GameText.t("移动速度（px/s）"), 125.0, 20.0, 800.0, 1.0],
	["dash_warning", GameText.t("冲撞预警（秒）"), 0.8, 0.05, 10.0, 0.05],
	["dash_speed", GameText.t("冲撞速度（px/s）"), 760.0, 40.0, 5000.0, 1.0],
	["dash_damage", GameText.t("冲撞伤害"), 16.0, 0.0, 1000.0, 1.0],
	["dash_push", GameText.t("冲撞击退（px）"), 44.0, 0.0, 500.0, 1.0],
	["wall_stun", GameText.t("一阶段撞墙减速时长（秒）"), 1.5, 0.05, 10.0, 0.05],
	["wall_speed_scale", GameText.t("撞墙恢复移速倍率"), 0.25, 0.05, 0.95, 0.05],
	["phase_two_wall_scale", GameText.t("二阶段撞墙恢复时长倍率"), 0.6, 0.05, 0.95, 0.05],
	["phase_two_cooldown_scale", GameText.t("二阶段技能冷却倍率"), 0.65, 0.05, 0.95, 0.05],
	["ring_warning", GameText.t("火焰环各层预警（秒）"), 0.75, 0.05, 10.0, 0.05],
	["ring_damage", GameText.t("火焰弹伤害"), 10.0, 0.0, 1000.0, 1.0],
	["ring_speed", GameText.t("火焰弹速度（px/s）"), 295.0, 20.0, 3000.0, 1.0],
	["ring_gap", GameText.t("火焰环缺口（度）"), 64.0, 30.0, 150.0, 1.0],
	["ring_count", GameText.t("火焰环弹位数"), 28.0, 8.0, 60.0, 1.0],
	["double_ring_interval", GameText.t("双环间隔／第二环预警（秒）"), 1.05, 0.15, 10.0, 0.05],
	["double_ring_offset", GameText.t("双环缺口错开角度"), 73.0, 10.0, 180.0, 1.0],
	["fire_warning", GameText.t("火球飞行与落点预警（秒）"), 0.85, 0.05, 10.0, 0.05],
	["double_fire_interval", GameText.t("双波火球落点间隔（秒）"), 0.65, 0.15, 10.0, 0.05],
	["fire_damage", GameText.t("火球落地伤害"), 7.0, 0.0, 1000.0, 1.0],
	["fire_radius", GameText.t("火球和地火半径（px）"), 34.0, 8.0, 140.0, 1.0],
	["fire_time", GameText.t("地火存续（秒）"), 3.0, 0.05, 15.0, 0.05],
	["fire_tick_damage", GameText.t("单次地火伤害"), 2.0, 0.0, 1000.0, 1.0],
	["fire_interval", GameText.t("地火伤害间隔（秒）"), 0.6, 0.05, 5.0, 0.05],
]
static var TIDE := [
	["health", GameText.t("生命"), 440.0, 1.0, 10000.0, 1.0],
	["move_speed", GameText.t("弹射速度（px/s）"), 330.0, 20.0, 1200.0, 1.0],
	["contact_damage", GameText.t("蓝色碰撞伤害"), 9.0, 0.0, 1000.0, 1.0],
	["contact_interval", GameText.t("碰撞伤害间隔（秒）"), 0.8, 0.05, 5.0, 0.05],
	["phase_two_speed_scale", GameText.t("二阶段弹射移速倍率"), 1.35, 1.05, 3.0, 0.05],
	["phase_two_cooldown_scale", GameText.t("二阶段技能冷却倍率"), 0.6, 0.05, 0.95, 0.05],
	["double_cast_interval", GameText.t("二阶段两波间隔（秒）"), 0.65, 0.15, 10.0, 0.05],
	["water_warning", GameText.t("水墙预警（秒）"), 1.0, 0.05, 10.0, 0.05],
	["water_speed", GameText.t("水墙速度（px/s）"), 345.0, 40.0, 3000.0, 1.0],
	["water_damage", GameText.t("水墙伤害"), 14.0, 0.0, 1000.0, 1.0],
	["water_gap", GameText.t("水墙缺口宽度（px）"), 120.0, 52.0, 300.0, 1.0],
	["water_recovery", GameText.t("水墙结束后摇（秒）"), 1.5, 0.05, 10.0, 0.05],
	["bubble_warning", GameText.t("泡泡预警（秒）"), 0.65, 0.05, 10.0, 0.05],
	["bubble_count", GameText.t("泡泡数量"), 4.0, 1.0, 8.0, 1.0],
	["bubble_health", GameText.t("泡泡生命"), 8.0, 1.0, 500.0, 1.0],
	["bubble_speed", GameText.t("泡泡速度（px/s）"), 112.0, 20.0, 800.0, 1.0],
	["bubble_time", GameText.t("泡泡存续（秒）"), 8.0, 0.05, 30.0, 0.05],
	["bubble_damage", GameText.t("泡泡爆裂伤害"), 8.0, 0.0, 1000.0, 1.0],
	["vortex_warning", GameText.t("漩涡预警（秒）"), 0.8, 0.05, 10.0, 0.05],
	["vortex_radius", GameText.t("漩涡牵引半径（px）"), 90.0, 26.0, 300.0, 1.0],
	["vortex_core", GameText.t("漩涡中心伤害半径（px，受外半径限制）"), 22.0, 5.0, 180.0, 1.0],
	["vortex_speed", GameText.t("漩涡牵引速度（px/s）"), 145.0, 0.0, 900.0, 1.0],
	["vortex_time", GameText.t("漩涡存续（秒）"), 8.0, 0.05, 30.0, 0.05],
	["vortex_damage", GameText.t("单次漩涡伤害"), 3.0, 0.0, 1000.0, 1.0],
	["vortex_interval", GameText.t("漩涡伤害间隔（秒）"), 0.5, 0.05, 5.0, 0.05],
	["summon_count", GameText.t("二阶段绿色近战目标数量"), 4.0, 0.0, 8.0, 1.0],
	["summon_interval", GameText.t("补员等待基准（秒，随机 ±25%）"), 2.0, 0.2, 30.0, 0.05],
]
static var VINE := [
	["health", GameText.t("生命"), 480.0, 1.0, 10000.0, 1.0],
	["rotation_speed", GameText.t("方阵旋转速度（度/秒）"), 12.0, 0.0, 60.0, 1.0],
	["phase_two_cooldown_scale", GameText.t("二阶段技能冷却倍率"), 0.65, 0.05, 0.95, 0.05],
	["double_cast_interval", GameText.t("二阶段两色间隔（秒）"), 0.65, 0.15, 10.0, 0.05],
	["vine_warning", GameText.t("藤蔓预警（秒）"), 1.0, 0.05, 10.0, 0.05],
	["vine_width", GameText.t("藤蔓宽度（px）"), 18.0, 4.0, 60.0, 1.0],
	["vine_time", GameText.t("藤蔓存续（秒）"), 8.0, 0.05, 30.0, 0.05],
	["vine_damage", GameText.t("单次藤蔓接触伤害"), 12.0, 0.0, 1000.0, 1.0],
	["vine_health", GameText.t("单条藤蔓耐久"), 60.0, 1.0, 1000.0, 1.0],
	["vine_interval", GameText.t("单条藤蔓接触伤害间隔（秒）"), 0.9, 0.05, 10.0, 0.05],
	["seed_warning", GameText.t("种子弹预警（秒）"), 0.6, 0.05, 10.0, 0.05],
	["seed_count", GameText.t("种子弹每波弹数"), 5.0, 1.0, 18.0, 1.0],
	["seed_waves", GameText.t("每种颜色的种子弹波数"), 3.0, 2.0, 8.0, 1.0],
	["seed_interval", GameText.t("同色种子弹波间隔（秒）"), 0.3, 0.05, 5.0, 0.05],
	["seed_spread", GameText.t("种子弹扇形全角（度）"), 58.0, 8.0, 180.0, 1.0],
	["seed_speed", GameText.t("种子弹速度（px/s）"), 375.0, 20.0, 3000.0, 1.0],
	["seed_damage", GameText.t("单颗种子弹伤害"), 7.0, 0.0, 1000.0, 1.0],
	["sweep_warning", GameText.t("横扫预警（秒）"), 0.6, 0.05, 10.0, 0.05],
	["sweep_range", GameText.t("横扫触发距离（px）"), 150.0, 85.0, 280.0, 1.0],
	["sweep_angle", GameText.t("横扫扇形全角（度）"), 95.0, 25.0, 180.0, 1.0],
	["sweep_cooldown", GameText.t("横扫冷却（秒）"), 7.0, 0.0, 30.0, 0.05],
	["sweep_damage", GameText.t("横扫伤害"), 13.0, 0.0, 1000.0, 1.0],
	["sweep_push", GameText.t("横扫击退（px）"), 86.0, 0.0, 500.0, 1.0],
	["laser_warning", GameText.t("激光预警（秒）"), 0.75, 0.05, 10.0, 0.05],
	["laser_time", GameText.t("激光持续（秒）"), 0.22, 0.05, 3.0, 0.01],
	["laser_width", GameText.t("激光宽度（px）"), 8.0, 2.0, 30.0, 1.0],
	["laser_damage", GameText.t("激光伤害"), 15.0, 0.0, 1000.0, 1.0],
	["laser_cooldown", GameText.t("激光冷却（秒）"), 4.5, 0.0, 30.0, 0.05],
]
static var CORE := [
	["health", GameText.t("生命"), 1000.0, 1.0, 10000.0, 1.0],
	["walk_speed", GameText.t("一阶段追击速度（px/s）"), 110.0, 20.0, 800.0, 1.0],
	["phase_two_speed_scale", GameText.t("二阶段移速倍率"), 1.4, 1.05, 3.0, 0.05],
	["phase_two_cooldown_scale", GameText.t("二阶段冷却倍率"), 1.0, 0.05, 2.0, 0.05],
	["contact_damage", GameText.t("本体接触伤害"), 8.0, 0.0, 1000.0, 1.0],
	["contact_interval", GameText.t("本体接触伤害间隔（秒）"), 0.85, 0.05, 10.0, 0.05],
	["attack_warning", GameText.t("复合与普通招式预警（秒）"), 0.8, 0.05, 10.0, 0.05],
	["chain_interval", GameText.t("第二波预警／火球连发间隔（秒）"), 0.65, 0.1, 10.0, 0.05],
	["dash_speed", GameText.t("冲撞速度（px/s）"), 730.0, 80.0, 1800.0, 1.0],
	["dash_damage", GameText.t("冲撞伤害"), 16.0, 0.0, 1000.0, 1.0],
	["dash_push", GameText.t("冲撞击退（px）"), 44.0, 0.0, 500.0, 1.0],
	["projectile_speed", GameText.t("弹幕速度（px/s）"), 285.0, 170.0, 1200.0, 1.0],
	["fan_count", GameText.t("扇形弹数"), 5.0, 3.0, 21.0, 1.0],
	["fan_angle", GameText.t("扇形全角（度）"), 55.0, 10.0, 150.0, 1.0],
	["fan_damage", GameText.t("单颗扇形弹伤害"), 7.0, 0.0, 1000.0, 1.0],
	["ring_count", GameText.t("普通环形弹位数"), 24.0, 12.0, 42.0, 1.0],
	["ring_gap", GameText.t("漩涡环形弹幕缺口（度）"), 64.0, 30.0, 150.0, 1.0],
	["ring_damage", GameText.t("单颗环形弹伤害"), 7.0, 0.0, 1000.0, 1.0],
	["vortex_radius", GameText.t("漩涡牵引半径（px）"), 90.0, 30.0, 220.0, 1.0],
	["vortex_core", GameText.t("漩涡伤害半径（px）"), 22.0, 4.0, 160.0, 1.0],
	["vortex_speed", GameText.t("漩涡牵引速度（px/s）"), 130.0, 0.0, 900.0, 1.0],
	["vortex_time", GameText.t("漩涡存续（秒）"), 6.0, 0.05, 30.0, 0.05],
	["vortex_damage", GameText.t("单次漩涡伤害"), 3.0, 0.0, 1000.0, 1.0],
	["vortex_interval", GameText.t("漩涡伤害间隔（秒）"), 0.5, 0.05, 5.0, 0.05],
	["laser_warning", GameText.t("瞄准激光预警（秒）"), 0.75, 0.05, 10.0, 0.05],
	["laser_time", GameText.t("瞄准激光持续（秒）"), 0.22, 0.05, 3.0, 0.01],
	["laser_width", GameText.t("激光宽度（px）"), 9.0, 2.0, 35.0, 1.0],
	["laser_damage", GameText.t("单次激光伤害"), 12.0, 0.0, 1000.0, 1.0],
	["bubble_count", GameText.t("每波追踪泡泡数"), 3.0, 1.0, 10.0, 1.0],
	["bubble_health", GameText.t("泡泡生命"), 8.0, 1.0, 500.0, 1.0],
	["bubble_speed", GameText.t("泡泡速度（px/s）"), 110.0, 20.0, 800.0, 1.0],
	["bubble_time", GameText.t("泡泡存续（秒）"), 6.0, 0.05, 30.0, 0.05],
	["bubble_damage", GameText.t("泡泡爆裂伤害"), 8.0, 0.0, 1000.0, 1.0],
	["center_speed", GameText.t("半血回到中央的速度（px/s）"), 480.0, 100.0, 1800.0, 1.0],
	["barrage_warning", GameText.t("转场弹幕预警（秒）"), 1.5, 0.05, 10.0, 0.05],
	["barrage_time", GameText.t("转场弹幕持续（秒）"), 10.0, 4.0, 30.0, 0.05],
	["barrage_fan_interval", GameText.t("转场扇形弹幕间隔（秒）"), 0.85, 0.2, 5.0, 0.05],
	["barrage_beam_interval", GameText.t("转场激光伤害间隔（秒）"), 0.65, 0.05, 10.0, 0.05],
	["barrage_ring_count", GameText.t("转场每轮环形弹数"), 30.0, 12.0, 58.0, 1.0],
	["barrage_ring_waves", GameText.t("转场环形弹幕轮数"), 6.0, 3.0, 12.0, 1.0],
	["summon_cooldown", GameText.t("二阶段召唤冷却（秒）"), 8.0, 0.0, 30.0, 0.05],
	["splash_time", GameText.t("二阶段溅色锁色（秒）"), 3.0, 0.0, 10.0, 0.05],
	["fire_cycle", GameText.t("特殊火焰弹组刷新间隔（秒）"), 5.0, 0.5, 30.0, 0.05],
	["fire_warning", GameText.t("火焰弹飞行与预警（秒）"), 0.85, 0.05, 10.0, 0.05],
	["fire_radius", GameText.t("火痕半径（px）"), 94.0, 20.0, 190.0, 1.0],
	["fire_time", GameText.t("火痕存续（秒）"), 7.0, 0.05, 30.0, 0.05],
	["fire_damage", GameText.t("火焰弹落地伤害"), 7.0, 0.0, 1000.0, 1.0],
	["fire_tick_damage", GameText.t("单次火痕伤害"), 2.0, 0.0, 1000.0, 1.0],
	["fire_interval", GameText.t("火痕伤害间隔（秒）"), 0.65, 0.05, 10.0, 0.05],
	["stain_time", GameText.t("离开火痕后保色（秒）"), 2.5, 0.0, 10.0, 0.05],
]


## 第 4.5 关的黑色精英「武器大师」：伤害是黑色攻击前的基础值（打白色 ×1.5、打彩色 ×2）。
static var MASTER := [
	["health", GameText.t("生命"), 300.0, 1.0, 10000.0, 1.0],
	["move_speed", GameText.t("移动速度（px/s）"), 150.0, 20.0, 800.0, 1.0],
	["rest_time", GameText.t("两套连招之间的间隔（秒）"), 0.7, 0.05, 10.0, 0.05],
	["combo_cooldown", GameText.t("同一套连招用完后多久才能再用（秒）"), 5.0, 0.0, 60.0, 0.1],
	["parry_stun", GameText.t("招架：双方硬直（秒）"), 0.5, 0.0, 5.0, 0.05],
	["parry_push", GameText.t("招架：双方弹开距离（px）"), 140.0, 0.0, 600.0, 1.0],
	["knife_range", GameText.t("小刀距离（px）"), 70.0, 20.0, 300.0, 1.0],
	["knife_windup", GameText.t("小刀预警（秒）"), 0.3, 0.05, 5.0, 0.05],
	["knife_damage", GameText.t("小刀伤害"), 5.0, 0.0, 1000.0, 1.0],
	["bleed_time", GameText.t("流血时长（秒）"), 3.0, 0.0, 30.0, 0.1],
	["bleed_damage", GameText.t("流血每 0.5 秒伤害"), 1.0, 0.0, 100.0, 0.5],
	["backflip_distance", GameText.t("回跳距离（px）"), 220.0, 0.0, 800.0, 1.0],
	["backflip_time", GameText.t("回跳用时（秒）"), 0.3, 0.05, 3.0, 0.05],
	["auto_windup", GameText.t("自动枪预警（秒）"), 0.3, 0.05, 5.0, 0.05],
	["auto_time", GameText.t("自动枪扫射时长（秒）"), 1.4, 0.1, 10.0, 0.05],
	["auto_interval", GameText.t("自动枪射击间隔（秒）"), 0.12, 0.02, 2.0, 0.01],
	["auto_damage", GameText.t("自动枪每发伤害"), 2.0, 0.0, 1000.0, 0.5],
	["auto_spread", GameText.t("自动枪散布（度）"), 12.0, 0.0, 90.0, 1.0],
	["auto_turn", GameText.t("扫射时转向速度（度 / 秒）"), 110.0, 0.0, 1080.0, 1.0],
	["auto_speed", GameText.t("自动枪弹速（px/s）"), 520.0, 50.0, 3000.0, 1.0],
	["auto_reach", GameText.t("自动枪射程（px）"), 620.0, 50.0, 2000.0, 1.0],
	["shotgun_range", GameText.t("散弹出手距离（px）"), 240.0, 50.0, 800.0, 1.0],
	["shotgun_windup", GameText.t("散弹预警（秒）"), 0.45, 0.05, 5.0, 0.05],
	["shotgun_pellets", GameText.t("散弹颗数"), 5.0, 1.0, 30.0, 1.0],
	["shotgun_spread", GameText.t("散弹散布（度）"), 40.0, 0.0, 180.0, 1.0],
	["shotgun_damage", GameText.t("散弹每颗伤害"), 3.0, 0.0, 1000.0, 0.5],
	["shotgun_push", GameText.t("散弹击退玩家（px）"), 150.0, 0.0, 600.0, 1.0],
	["shotgun_speed", GameText.t("散弹弹速（px/s）"), 480.0, 50.0, 3000.0, 1.0],
	["shotgun_reach", GameText.t("散弹射程（px）"), 320.0, 50.0, 2000.0, 1.0],
	["dash_windup", GameText.t("冲刺预警（秒）"), 0.25, 0.05, 5.0, 0.05],
	["dash_speed", GameText.t("冲刺速度（px/s）"), 900.0, 100.0, 5000.0, 1.0],
	["sword_windup", GameText.t("剑预警（秒）"), 0.25, 0.05, 5.0, 0.05],
	["sword_range", GameText.t("剑距离（px）"), 105.0, 20.0, 400.0, 1.0],
	["sword_arc", GameText.t("剑扫击角（度）"), 140.0, 10.0, 360.0, 1.0],
	["sword_damage", GameText.t("剑伤害"), 8.0, 0.0, 1000.0, 1.0],
	["sword_push", GameText.t("剑击退玩家（px）"), 60.0, 0.0, 600.0, 1.0],
	["weak_time", GameText.t("剑命中后虚弱（秒）"), 3.0, 0.0, 30.0, 0.1],
	["pistol_windup", GameText.t("手枪第一发预警（秒）"), 0.35, 0.05, 5.0, 0.05],
	["pistol_interval", GameText.t("手枪连点间隔（秒）"), 0.3, 0.05, 5.0, 0.05],
	["pistol_shots", GameText.t("手枪连点发数"), 3.0, 1.0, 20.0, 1.0],
	["pistol_damage", GameText.t("手枪每发伤害"), 4.0, 0.0, 1000.0, 0.5],
	["pistol_speed", GameText.t("手枪弹速（px/s）"), 620.0, 50.0, 3000.0, 1.0],
]


static func fields(id: String) -> Array:
	match id:
		"triangle":
			return COMMON + TRIANGLE
		"tide":
			return COMMON + TIDE
		"vine":
			return COMMON + VINE
		"core":
			return COMMON.slice(1) + CORE
		"master":
			return MASTER
	return []


static func defaults() -> Dictionary:
	var result := {}
	for id in NAMES:
		var values := {}
		for field: Array in fields(id):
			values[field[0]] = field[2]
		result[id] = values
	return result
