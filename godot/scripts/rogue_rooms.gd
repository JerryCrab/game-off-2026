extends RefCounted
## 肉鸽房间测试的数据。坐标单位是格，房间统一 24×16 格，左上角为 (0, 0)。
## 敌人组字段：type 敌人类型，color 颜色（W/R/G/B/K），beh 默认行为，members 成员坐标 [x, y]
## 或 [x, y, 单独颜色]，wave 出场波次（0 为开场就在），r 游荡半径或风筝保持距离，route 路径点，
## loop 巡逻是否成环，f 初始朝向（度，0 为右，90 为下）。

## 敌人类型。ranged 决定使用远程场景；shots/spread 为散射弹数和总角度；splash 为溅色秒数。
## push 为普通攻击命中时把玩家击退的距离（px），kb 为受玩家击退和停顿的倍率（精英更稳）。
## weapon 为它用的武器（只用于设置菜单显示，敌人不再掉武器）。
## size 为体型缩放；loot 为颜料与回血掉落倍率（色虫成群出现，单只掉得少）。
static var TYPES := {
	"T01": {"name": GameText.t("训练木桩"), "ranged": false, "hp": 10, "speed": 0.0, "damage": 0, "interval": 9.0,
		"windup": 0.3, "range": 48.0},
	"M01": {"name": GameText.t("白色游荡者"), "ranged": false, "hp": 40, "speed": 80.0, "damage": 8, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M02": {"name": GameText.t("刀兵"), "ranged": false, "hp": 30, "speed": 150.0, "damage": 10, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M03": {"name": GameText.t("枪手"), "ranged": true, "hp": 25, "speed": 80.0, "damage": 8, "interval": 1.5,
		"windup": 0.42, "range": 380.0, "weapon": "pistol"},
	"M04": {"name": GameText.t("重刃"), "ranged": false, "hp": 45, "speed": 115.0, "damage": 14, "interval": 1.6,
		"windup": 0.6, "range": 72.0, "push": 70.0, "kb": 0.7,
		"weapon": "sword"},
	"M05": {"name": GameText.t("机枪手"), "ranged": true, "hp": 30, "speed": 90.0, "damage": 4, "interval": 0.45,
		"windup": 0.2, "range": 360.0, "weapon": "automatic"},
	"M06": {"name": GameText.t("散弹手"), "ranged": true, "hp": 25, "speed": 90.0, "damage": 5, "interval": 1.4,
		"windup": 0.45, "range": 230.0, "shots": 4, "spread": 30.0,
		"weapon": "shotgun"},
	"M07": {"name": GameText.t("黑色小怪"), "ranged": false, "hp": 40, "speed": 110.0, "damage": 10, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M08": {"name": GameText.t("色虫"), "ranged": false, "hp": 8, "speed": 150.0, "damage": 4, "interval": 1.0,
		"windup": 0.25, "range": 40.0, "kb": 1.5, "size": 0.7, "loot": 0.25},
	"E01": {"name": GameText.t("溅色精英"), "ranged": false, "hp": 100, "speed": 130.0, "damage": 12, "interval": 1.3,
		"windup": 0.45, "range": 64.0, "splash": 3.0, "elite": true, "push": 50.0, "kb": 0.5,
		"weapon": "sword"},
	"E02": {"name": GameText.t("武器大师（Boss 级，数值见 Boss 页）"), "ranged": true, "hp": 120, "speed": 70.0, "damage": 8, "interval": 1.6,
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
## 最后一位为 0 的开场出现，为 1 的在 Boss 进入第二阶段时出现。
## 赤焰三角上红下蓝（蓝、绿克制）；潮汐圆环一阶段绿、二阶段蓝（红、绿克制）；藤蔓方阵红绿相间（蓝、红克制）。
const BOSS_BUCKETS := {
	Encounter.TRIANGLE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "G", 40, 0], [20, 13, "R", 40, 0],
		[12, 2, "B", 40, 1], [12, 14, "G", 40, 1]],
	Encounter.RING: [[5, 3, "R", 40, 0], [5, 13, "G", 40, 0], [20, 13, "R", 40, 0],
		[12, 2, "G", 40, 1], [12, 14, "G", 40, 1]],
	Encounter.VINE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "B", 40, 0], [20, 13, "R", 40, 0],
		[2, 4, "B", 40, 1], [22, 12, "R", 40, 1]],
	Encounter.CORE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "G", 40, 0],
		[20, 13, "R", 40, 0], [12, 2, "B", 40, 0], [12, 14, "G", 40, 0],
		[2, 4, "R", 40, 1], [22, 12, "G", 40, 1], [22, 4, "B", 40, 1]],
}

static var ROOMS := [
	{
		"id": "1", "name": GameText.t("颜色与武器"), "group": GameText.t("第 1 关 · 教学"), "tier": 0, "checkpoint": true, "tutorial": true,
		"hud_intro": GameText.t("在教学房练习基础操作、颜色克制和武器切换。"),
		"desc": GameText.t("新手教程，教颜色和武器切换。三色颜料开局就有，武器栏开局有小刀和手枪。木桩学攻击 → 单击 Shift 轮流换红绿蓝，红克绿 → 绿克蓝 → 蓝克红，躲枪手子弹 → 远处两个枪手用手枪（按 2）、冲到身边的刀兵用小刀（按 1），Tab 也能切 → 三色一起来，长按 Shift 用轮盘直接选色。"),
		"cover": [[15, 11, 2, 2], [9, 7, 1, 2], [15, 3, 2, 2]], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"labels": [[5.6, 14.6, GameText.t("红克绿 · 绿克蓝 · 蓝克红")]],
		"buckets": [], "weapons": [],
		"hints": {0: GameText.t("① 打掉木桩：WASD 移动，鼠标瞄准，左键攻击"),
			1: GameText.t("② 单击 左Shift 换色，红 → 绿 → 蓝 轮流。红克绿：换成红色打绿色"),
			2: GameText.t("③ 绿克蓝：再单击 左Shift 换到绿色"),
			3: GameText.t("④ 蓝克红：换到蓝色。枪手会开枪，躲到掩体后面"),
			4: GameText.t("⑤ 远处枪手按 2 换手枪，近身刀兵按 1 换小刀（Tab 也能换，长按出轮盘）"),
			5: GameText.t("⑥ 三种颜色一起来：长按 左Shift 打开轮盘，时间变慢，鼠标指向要的颜色后松开")},
		"groups": [
			{"type": "T01", "color": "W", "beh": "静止", "members": [[5, 4]], "wave": 0},
			{"type": "M02", "color": "G", "beh": "游荡", "members": [[13, 5], [13, 11]], "wave": 1, "r": 2},
			{"type": "M02", "color": "B", "beh": "游荡", "members": [[19, 5], [19, 11]], "wave": 2, "r": 2},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 4]], "wave": 3},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[21, 12.5]], "wave": 3, "f": 180},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[21.5, 2.5], [21.5, 13.5]], "wave": 4, "f": 180},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[22, 8]], "wave": 4},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 3]], "wave": 5},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[21, 8]], "wave": 5},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[21, 13]], "wave": 5},
		],
	},
	{
		"id": "2", "name": GameText.t("三色三波"), "group": GameText.t("第 2 关"), "tier": 1,
		"hud_intro": GameText.t("依次迎战红、绿、蓝三拨敌人，集齐常规武器。"),
		"desc": GameText.t("3 波，每波主打一种颜色，没有黑色。每波开始时左边地上送一把新武器（捡起后一直持有，没捡的清房时自动放进武器栏），这一波的敌人正好适合它，打到 Boss 前常规武器全部到手。第 1 波红色：三个刀兵围上来、两个枪手在远处开枪，送剑（按住左键旋转，推开近身的，弹开子弹）。第 2 波绿色：两群色虫加冲刺怪冲过来，送散弹枪（一枪喷倒一群）。第 3 波蓝色：血厚的重刃、变色怪，送自动枪（专打单个硬目标）。第 2、3 波大部分是带技能的怪（色虫除外），生命 ×2，头顶有标记。蓝桶开场就有，红桶、绿桶分别在第 1、2 波清完后出现，正好克下一波。"),
		"cover": LAYOUT_A, "pigments": [30, 30, 30], "next_wave": 1, "drop": 1.0,
		"buckets": [[12, 8, "B", 40, 0], [12, 1.5, "R", 40, 1], [12, 14.5, "G", 40, 2]],
		"weapons": [],
		"wave_weapons": {1: [4.5, 8, "sword"], 2: [4, 5.5, "shotgun"], 3: [4, 10.5, "automatic"]},
		"hints": {1: GameText.t("第 1 波 · 红色为主：蓝克红。刀兵围上来时捡剑按住左键转，推开它们、弹开枪手子弹"),
			2: GameText.t("第 2 波 · 绿色为主：红克绿。两群色虫冲过来，换散弹枪贴近喷。头顶橙色双箭头的会冲刺，往侧面躲"),
			3: GameText.t("第 3 波 · 蓝色为主：绿克蓝。重刃血厚，用自动枪按住打。头顶三色点的会变色，三色圈转完赶紧换色")},
		"groups": [
			{"type": "M03", "color": "R", "beh": "据守", "members": [[21.5, 2], [21.5, 14]], "wave": 1, "f": 180},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 8], [12, 1.5], [12, 14.5]], "wave": 1},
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
		"id": MID_BOSS_ROOM, "name": GameText.t("双色 Boss"), "group": GameText.t("第 3 关"), "tier": 1, "checkpoint": true, "type": "boss",
		"hud_intro": GameText.t("本局的双色对手从三位 Boss 中随机选出。"),
		"desc": GameText.t("每局随机遇到赤焰三角、潮汐圆环或藤蔓方阵。Esc 可指定对手进行测试。"),
		"cover": [], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"buckets": [], "weapons": [], "hints": {}, "groups": [],
	},
	{
		"id": "4", "name": GameText.t("黑潮"), "group": GameText.t("第 4 关"), "tier": 2, "checkpoint": true, "branch": true, "branch_hidden": true,
		"hud_intro": GameText.t("黑色敌人加入战斗，几拨敌人会相互重叠。"),
		"desc": GameText.t("3 波，比第 2 关更多更挤，上一波剩 2 只就刷下一波。开始出现黑色（双击 Shift 换白色打，不耗颜料，打死掉三色）。常规武器第 2 关已经全部给齐，这里不再送。第 1 波四面围上来，用剑转起来推开（转满 6 秒或颜料用完会晕 2 秒）；第 2 波溅色精英和重刃，用自动枪；第 3 波四群色虫，用散弹枪。每波大部分是冲刺怪、变色怪（色虫除外）。上方墙上有道裂缝，清房后走近能打开暗门通往第 4.5 关。"),
		"cover": LAYOUT_B, "pigments": [30, 30, 30], "next_wave": 2, "drop": 1.0,
		"buckets": [[2, 13, "R", 40, 0], [12, 5.5, "G", 40, 1], [12, 10.5, "B", 40, 2]],
		"weapons": [],
		"hints": {1: GameText.t("四面围上来：按数字键或 Tab 换剑，按住左键转起来把怪推开。黑色敌人双击 左Shift 换白色打"),
			2: GameText.t("第 2 波 · 溅色精英和重刃血厚：数字键或 Tab 换自动枪按住打。被精英砍中会被染色 3 秒"),
			3: GameText.t("第 3 波 · 四群色虫：换散弹枪贴近喷，每群颜色不同，记得换克制色")},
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
		"id": "S", "name": GameText.t("黑色宝库"), "group": GameText.t("第 4.5 关 · 岔路"), "tier": 2, "checkpoint": true, "exit_open": true,
		"reward_weapon": "rainbow",
		"hud_intro": GameText.t("这是武器大师的关卡和阶段介绍。"),
		"desc": GameText.t("可选关，从第 4 关的暗门进来。守关的是黑色精英「武器大师」，会用全部五种常规武器按距离打连招：贴身小刀划一刀（流血）→ 回跳 → 自动枪扫射；中距离散弹轰退你 → 冲刺贴近 → 剑横扫（虚弱）；远了用手枪连点或冲过来。每一下都有预警，头上写着正在用的武器；同一套招用过后一阵子不会再用。它出剑时你也用剑打它会「招架」：双方硬直 0.5 秒后弹开。用白色打。打赢掉彩虹枪（自动枪手感，子弹自动变克制色），宝库里的三色颜料桶装满。出口一直开着，不想打随时可以走，出去就是第 5 关。"),
		"cover": [[11, 9, 2, 2], [5, 11, 2, 2], [17, 4, 2, 2]], "pigments": [30, 30, 30], "next_wave": 0, "drop": 1.0,
		"buckets": [[8, 4, "R", 100, 1], [12, 4, "G", 100, 1], [16, 4, "B", 100, 1]], "weapons": [],
		"hints": {1: GameText.t("武器大师守着彩虹枪：看它头上的武器名躲连招，双击 左Shift 换白色打。不想打随时走出口")},
		"groups": [
			{"type": "E02", "color": "K", "beh": "警戒", "members": [[19, 8]], "wave": 1, "f": 180},
		],
	},
	{
		"id": FINAL_BOSS_ROOM, "name": GameText.t("虚色之核"), "group": GameText.t("第 5 关"), "tier": 3, "checkpoint": true, "type": "boss",
		"hud_intro": GameText.t("这是虚色之核 Boss 的关卡和阶段介绍。"),
		"desc": GameText.t("击败虚色之核和它召唤的近战小怪，开启通关出口。"),
		"cover": [], "pigments": [40, 40, 40], "next_wave": 0, "drop": 1.0,
		"buckets": [], "weapons": [], "hints": {}, "groups": [],
	},
]


static func index_of(id: String) -> int:
	for index in range(ROOMS.size()):
		if ROOMS[index]["id"] == id:
			return index
	return -1
