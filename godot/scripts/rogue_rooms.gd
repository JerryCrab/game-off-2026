extends RefCounted
## 肉鸽房间测试的数据。坐标单位是格，房间统一 24×16 格，左上角为 (0, 0)。
## 敌人组字段：type 敌人类型，color 颜色（W/R/G/B/K），beh 默认行为，members 成员坐标 [x, y]
## 或 [x, y, 单独颜色]，wave 出场波次（0 为开场就在），r 游荡半径或风筝保持距离，route 路径点，
## loop 巡逻是否成环，f 初始朝向（度，0 为右，90 为下）。

## 敌人类型。ranged 决定使用远程场景；shots/spread 为散射弹数和总角度；splash 为溅色秒数。
## push 为普通攻击命中时把玩家击退的距离（px），kb 为受玩家击退和停顿的倍率（精英更稳）。
## weapon 为它用的武器，被打死时按 weapon_drop（%）的概率掉在原地（教学房不掉）。
## size 为体型缩放；loot 为颜料与回血掉落倍率（色虫成群出现，单只掉得少）。
const TYPES := {
	"T01": {"name": "训练木桩", "ranged": false, "hp": 10, "speed": 0.0, "damage": 0, "interval": 9.0,
		"windup": 0.3, "range": 48.0},
	"M01": {"name": "白色游荡者", "ranged": false, "hp": 40, "speed": 80.0, "damage": 8, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M02": {"name": "刀兵", "ranged": false, "hp": 30, "speed": 150.0, "damage": 10, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M03": {"name": "枪手", "ranged": true, "hp": 25, "speed": 80.0, "damage": 8, "interval": 1.5,
		"windup": 0.42, "range": 380.0, "weapon": "pistol", "weapon_drop": 20},
	"M04": {"name": "重刃", "ranged": false, "hp": 45, "speed": 115.0, "damage": 14, "interval": 1.6,
		"windup": 0.6, "range": 72.0, "push": 70.0, "kb": 0.7,
		"weapon": "sword", "weapon_drop": 30},
	"M05": {"name": "机枪手", "ranged": true, "hp": 30, "speed": 90.0, "damage": 4, "interval": 0.45,
		"windup": 0.2, "range": 360.0, "weapon": "automatic", "weapon_drop": 25},
	"M06": {"name": "散弹手", "ranged": true, "hp": 25, "speed": 90.0, "damage": 5, "interval": 1.4,
		"windup": 0.45, "range": 230.0, "shots": 4, "spread": 30.0,
		"weapon": "shotgun", "weapon_drop": 25},
	"M07": {"name": "黑色小怪", "ranged": false, "hp": 40, "speed": 110.0, "damage": 10, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M08": {"name": "色虫", "ranged": false, "hp": 8, "speed": 150.0, "damage": 4, "interval": 1.0,
		"windup": 0.25, "range": 40.0, "kb": 1.5, "size": 0.7, "loot": 0.25},
	"E01": {"name": "溅色精英", "ranged": false, "hp": 100, "speed": 130.0, "damage": 12, "interval": 1.3,
		"windup": 0.45, "range": 64.0, "splash": 3.0, "elite": true, "push": 50.0, "kb": 0.5,
		"weapon": "sword", "weapon_drop": 50},
	"E02": {"name": "黑色精英", "ranged": true, "hp": 120, "speed": 70.0, "damage": 8, "interval": 1.6,
		"windup": 0.5, "range": 300.0, "shots": 5, "spread": 40.0, "elite": true, "kb": 0.4},
}

const LAYOUT_A := [[6, 3, 2, 2], [16, 3, 2, 2], [6, 11, 2, 2], [16, 11, 2, 2]]
const LAYOUT_B := [[8, 7, 8, 2], [3, 3, 2, 2], [19, 11, 2, 2]]
const LAYOUT_C := [[7, 4, 4, 1], [13, 4, 4, 1], [7, 11, 4, 1], [13, 11, 4, 1],
	[7, 5, 1, 2], [7, 9, 1, 2], [16, 5, 1, 2], [16, 9, 1, 2]]
const OUTER := [[5, 2.5], [19, 2.5], [19, 13.5], [5, 13.5]]
const WALL_RING := [[6, 5], [18, 5], [18, 11], [6, 11]]

## next_wave：上一波剩几只时刷下一波。drop：颜料与回血掉落倍率。pigments：进房时红绿蓝颜料。
## buckets：[x, y, 颜色, 容量, 第几波清完后出现]。weapons：[x, y, 武器]。
## gates：某一波开始前玩家必须拥有的颜色。hints：每一波开始时的提示。
## checkpoint：进入这个房间时存档，阵亡后回到这里，按默认状态重来。
## tutorial：教学房，不做进房颜料保底和清房奖励。
## 敌人组的 skill：这一组带的技能，"dash" 冲刺（仅近战）、"recolor" 变色，可写列表。带技能的敌人
## 头顶有常驻标记，生命乘「带技能的敌人生命倍率」（默认 ×2）。
## 敌人组的 leash：活动范围半径（格）。只对追击、游荡、警戒、巡逻生效，以出生点为圆心（巡逻以路线为中线）。
## 玩家在范围外不会主动追；追着玩家出了范围、玩家也在范围外时回去，继续警戒 / 游荡 / 巡逻。
## branch：清房后上方开岔路通向 BRANCH_ROOM；branch_hidden：岔路平时只是墙上的裂缝，清房后走近才显出暗门。
## exit_open：出口一开始就开着，随时可以离开。reward_weapon：清房后在最后一个敌人倒下的地方掉落的武器。
## wave_weapons：{波次: [x, y, 武器]}，这一波开始时把一把新武器放在地上，配合这一波的敌人配置。
## 一局的路线：每一步从列表里随机选一个房间（现在每步只有一个）。第 4 关的暗门通向 S（第 4.5 关），
## 从 S 的出口出来接着走第 5 关。
enum Encounter { NORMAL, TRIANGLE, RING, VINE, CORE }

const RUN := [["1"], ["2"], ["3"], ["4"], ["5"]]
const BRANCH_ROOM := "S"
const MID_BOSS_ROOM := "3"
const FINAL_BOSS_ROOM := "5"
const MID_BOSS_CHOICES: Array[Encounter] = [Encounter.TRIANGLE, Encounter.RING, Encounter.VINE]
const BOSS_BUCKETS := {
	Encounter.TRIANGLE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "B", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.RING: [[5, 3, "G", 40, 0], [5, 13, "G", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.VINE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "B", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.CORE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "G", 40, 0],
		[20, 13, "R", 40, 0], [12, 2, "B", 40, 0], [12, 14, "G", 40, 0]],
}

const ROOMS := [
	{
		"id": "1", "name": "颜色切换", "group": "第 1 关 · 教学", "tier": 0, "checkpoint": true, "tutorial": true,
		"desc": "新手教程，教颜色切换。三色颜料开局就有。木桩学攻击 → 单击 Shift 轮流换红绿蓝，红克绿 → 绿克蓝 → 蓝克红，躲枪手子弹 → 三色一起来，长按 Shift 用轮盘直接选色。",
		"cover": [[15, 11, 2, 2], [9, 7, 1, 2], [15, 3, 2, 2]], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"labels": [[5.6, 14.6, "红克绿 · 绿克蓝 · 蓝克红"]],
		"buckets": [], "weapons": [],
		"hints": {0: "① 打掉木桩：WASD 移动，鼠标瞄准，左键攻击",
			1: "② 单击 左Shift 换色，红 → 绿 → 蓝 轮流。红克绿：换成红色打绿色",
			2: "③ 绿克蓝：再单击 左Shift 换到绿色",
			3: "④ 蓝克红：换到蓝色。枪手会开枪，躲到掩体后面",
			4: "⑤ 三种颜色一起来：长按 左Shift 打开轮盘，时间变慢，鼠标指向要的颜色后松开"},
		"groups": [
			{"type": "T01", "color": "W", "beh": "静止", "members": [[5, 4]], "wave": 0},
			{"type": "M02", "color": "G", "beh": "游荡", "members": [[13, 5], [13, 11]], "wave": 1, "r": 2},
			{"type": "M02", "color": "B", "beh": "游荡", "members": [[19, 5], [19, 11]], "wave": 2, "r": 2},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 4]], "wave": 3},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[21, 12.5]], "wave": 3, "f": 180},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 3]], "wave": 4},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[21, 8]], "wave": 4},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[21, 13]], "wave": 4},
		],
	},
	{
		"id": "2", "name": "三色三波", "group": "第 2 关", "tier": 1,
		"desc": "3 波，每波主打一种颜色，没有黑色，每波开始时左边地上送一把新武器，这一波的敌人正好适合它。第 1 波红色：枪手躲在远处角落，送手枪（射程比枪手远）。第 2 波绿色：两群色虫加冲刺怪冲过来，送散弹枪（一枪喷倒一群）。第 3 波蓝色：血厚的重刃、变色怪，送自动枪（专打单个硬目标）。第 2、3 波大部分是带技能的怪（色虫除外），生命 ×2，头顶有标记。蓝桶开场就有，红桶、绿桶分别在第 1、2 波清完后出现，正好克下一波。",
		"cover": LAYOUT_A, "pigments": [30, 30, 30], "next_wave": 1, "drop": 1.0,
		"buckets": [[12, 8, "B", 40, 0], [12, 1.5, "R", 40, 1], [12, 14.5, "G", 40, 2]],
		"weapons": [],
		"wave_weapons": {1: [4, 8, "pistol"], 2: [4, 5.5, "shotgun"], 3: [4, 10.5, "automatic"]},
		"hints": {1: "第 1 波 · 红色为主：蓝克红。枪手躲在远处，捡左边的手枪从掩体后点掉它们",
			2: "第 2 波 · 绿色为主：红克绿。两群色虫冲过来，换散弹枪贴近喷。头顶橙色双箭头的会冲刺，往侧面躲",
			3: "第 3 波 · 蓝色为主：绿克蓝。重刃血厚，用自动枪按住打。头顶三色点的会变色，三色圈转完赶紧换色"},
		"groups": [
			{"type": "M03", "color": "R", "beh": "据守", "members": [[21.5, 2], [21.5, 14]], "wave": 1, "f": 180},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 8]], "wave": 1},
			{"type": "M02", "color": "G", "beh": "游荡", "members": [[12, 4.5]], "wave": 1, "r": 2, "leash": 4},
			{"type": "M08", "color": "G", "beh": "追击", "members": [[20, 2], [21, 3], [22, 2], [20.5, 4], [22, 4]], "wave": 2},
			{"type": "M08", "color": "G", "beh": "追击", "members": [[20, 14], [21, 13], [22, 14], [20.5, 12], [22, 12]], "wave": 2},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[22, 7], [22, 9]], "wave": 2, "skill": "dash"},
			{"type": "M02", "color": "G", "beh": "游荡", "members": [[12, 11.5]], "wave": 2, "skill": "dash", "r": 2, "leash": 4},
			{"type": "M04", "color": "B", "beh": "追击", "members": [[21, 4], [21, 12]], "wave": 3, "skill": "dash"},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[22, 8]], "wave": 3, "skill": "recolor"},
			{"type": "M02", "color": "B", "beh": "巡逻", "members": [[12, 2]], "wave": 3, "skill": "recolor",
				"route": [[5, 2], [19, 2]], "leash": 3},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[20, 8]], "wave": 3, "f": 180, "skill": "recolor"},
		],
	},
	{
		"id": MID_BOSS_ROOM, "name": "双色 Boss", "group": "第 3 关", "tier": 1, "checkpoint": true, "type": "boss",
		"desc": "每局随机遇到赤焰三角、潮汐圆环或藤蔓方阵。Esc 可指定对手进行测试。",
		"cover": [], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"buckets": [], "weapons": [], "hints": {}, "groups": [],
	},
	{
		"id": "4", "name": "黑潮", "group": "第 4 关", "tier": 2, "checkpoint": true, "branch": true, "branch_hidden": true,
		"desc": "3 波，比第 2 关更多更挤，上一波剩 2 只就刷下一波。开始出现黑色（双击 Shift 换白色打，不耗颜料，打死掉三色）。每波开始时左边送一把武器：第 1 波四面围上来，送剑（一剑横扫击退并减速）；第 2 波溅色精英和重刃，送自动枪；第 3 波四群色虫，送散弹枪。每波大部分是冲刺怪、变色怪（色虫除外）。上方墙上有道裂缝，清房后走近能打开暗门通往第 4.5 关。",
		"cover": LAYOUT_B, "pigments": [30, 30, 30], "next_wave": 2, "drop": 1.0,
		"buckets": [[2, 13, "R", 40, 0], [12, 5.5, "G", 40, 1], [12, 10.5, "B", 40, 2]],
		"weapons": [],
		"wave_weapons": {1: [4.5, 8, "sword"], 2: [4.5, 6, "automatic"], 3: [4.5, 10.5, "shotgun"]},
		"hints": {1: "四面围上来：捡左边的剑，一剑横扫击退并减速一片。黑色敌人双击 左Shift 换白色打",
			2: "第 2 波 · 溅色精英和重刃血厚：换自动枪按住打。被精英砍中会被染色 3 秒",
			3: "第 3 波 · 四群色虫：换散弹枪贴近喷，每群颜色不同，记得换克制色"},
		"groups": [
			{"type": "M02", "color": "R", "beh": "包抄", "members": [[12, 1.5]], "wave": 1, "skill": "dash",
				"route": [[12, 1.5], [5, 1.5], [4, 6]]},
			{"type": "M02", "color": "R", "beh": "包抄", "members": [[12, 14.5]], "wave": 1, "skill": "dash",
				"route": [[12, 14.5], [5, 14.5], [4, 10]]},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[22, 3], [22, 13]], "wave": 1, "skill": "dash"},
			{"type": "M08", "color": "B", "beh": "包抄", "members": [[16, 1.5], [17, 2.5], [18, 1.5]], "wave": 1,
				"route": [[17, 1.5], [6, 2], [5, 7]]},
			{"type": "M08", "color": "R", "beh": "包抄", "members": [[16, 14.5], [17, 13.5], [18, 14.5]], "wave": 1,
				"route": [[17, 14.5], [6, 14], [5, 9]]},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[21, 8]], "wave": 1},
			{"type": "E01", "color": "R", "beh": "追击", "members": [[21, 8]], "wave": 2},
			{"type": "M04", "color": "G", "beh": "巡逻", "members": [[18, 5], [6, 11]], "wave": 2, "skill": "dash",
				"route": WALL_RING, "loop": true, "leash": 3},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[17.5, 6], [17.5, 10]], "wave": 2, "f": 180, "skill": "recolor"},
			{"type": "M07", "color": "K", "beh": "游荡", "members": [[12, 1.5]], "wave": 2, "skill": "dash", "r": 2, "leash": 4},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[22, 14.5]], "wave": 2},
			{"type": "M08", "color": "R", "beh": "追击", "members": [[20, 1.5], [21, 2.5], [22, 1.5], [21, 1]], "wave": 3},
			{"type": "M08", "color": "G", "beh": "追击", "members": [[20, 14.5], [21, 13.5], [22, 14.5], [21, 15]], "wave": 3},
			{"type": "M08", "color": "B", "beh": "包抄", "members": [[12, 1], [13, 1.8], [11, 1.8], [12, 2.6]], "wave": 3,
				"route": [[12, 1.5], [5, 2], [4, 6]]},
			{"type": "M08", "color": "K", "beh": "包抄", "members": [[12, 15], [13, 14.2], [11, 14.2]], "wave": 3,
				"route": [[12, 14.5], [5, 14], [4, 10]]},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[22, 8]], "wave": 3, "skill": ["dash", "recolor"]},
			{"type": "M06", "color": "G", "beh": "据守", "members": [[17.5, 6], [17.5, 10]], "wave": 3, "f": 180, "skill": "recolor"},
		],
	},
	{
		"id": "S", "name": "黑色宝库", "group": "第 4.5 关 · 岔路", "tier": 2, "checkpoint": true, "exit_open": true,
		"reward_weapon": "rainbow",
		"desc": "可选关，从第 4 关的暗门进来。只有一只黑色精英，用白色打。打赢掉彩虹枪，宝库里的三色颜料桶装满。出口一直开着，不想打随时可以走，出去就是第 5 关。",
		"cover": [[11, 9, 2, 2], [5, 11, 2, 2], [17, 4, 2, 2]], "pigments": [30, 30, 30], "next_wave": 0, "drop": 1.0,
		"buckets": [[8, 4, "R", 100, 1], [12, 4, "G", 100, 1], [16, 4, "B", 100, 1]], "weapons": [],
		"hints": {1: "黑色精英守着彩虹枪：双击 左Shift 换白色打它。不想打随时走右边出口去第 5 关"},
		"groups": [
			{"type": "E02", "color": "K", "beh": "警戒", "members": [[19, 8]], "wave": 1, "f": 180},
		],
	},
	{
		"id": FINAL_BOSS_ROOM, "name": "虚色之核", "group": "第 5 关", "tier": 3, "checkpoint": true, "type": "boss",
		"desc": "击败虚色之核和它召唤的近战小怪，开启通关出口。",
		"cover": [], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"buckets": [], "weapons": [], "hints": {}, "groups": [],
	},
]


static func index_of(id: String) -> int:
	for index in range(ROOMS.size()):
		if ROOMS[index]["id"] == id:
			return index
	return -1
