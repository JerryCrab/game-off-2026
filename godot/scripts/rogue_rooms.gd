extends RefCounted
## 肉鸽房间测试的数据。坐标单位是格，房间统一 24×16 格，左上角为 (0, 0)。
## 敌人组字段：type 敌人类型，color 颜色（W/R/G/B/K），beh 默认行为，members 成员坐标 [x, y]
## 或 [x, y, 单独颜色]，wave 出场波次（0 为开场就在），r 游荡半径或风筝保持距离，route 路径点，
## loop 巡逻是否成环，f 初始朝向（度，0 为右，90 为下）。

## 敌人类型。ranged 决定使用远程场景；shots/spread 为散射弹数和总角度；splash 为溅色秒数。
## push 为普通攻击命中时把玩家击退的距离（px），kb 为受玩家击退和停顿的倍率（精英更稳）。
const TYPES := {
	"T01": {"name": "训练木桩", "ranged": false, "hp": 10, "speed": 0.0, "damage": 0, "interval": 9.0,
		"windup": 0.3, "range": 48.0},
	"M01": {"name": "白色游荡者", "ranged": false, "hp": 40, "speed": 80.0, "damage": 8, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M02": {"name": "刀兵", "ranged": false, "hp": 40, "speed": 150.0, "damage": 10, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"M03": {"name": "枪手", "ranged": true, "hp": 30, "speed": 80.0, "damage": 8, "interval": 1.5,
		"windup": 0.42, "range": 380.0},
	"M04": {"name": "重刃", "ranged": false, "hp": 50, "speed": 115.0, "damage": 14, "interval": 1.6,
		"windup": 0.6, "range": 72.0, "push": 70.0, "kb": 0.7},
	"M05": {"name": "机枪手", "ranged": true, "hp": 35, "speed": 90.0, "damage": 4, "interval": 0.45,
		"windup": 0.2, "range": 360.0},
	"M06": {"name": "散弹手", "ranged": true, "hp": 40, "speed": 90.0, "damage": 5, "interval": 1.4,
		"windup": 0.45, "range": 230.0, "shots": 4, "spread": 30.0},
	"M07": {"name": "黑色小怪", "ranged": false, "hp": 60, "speed": 110.0, "damage": 12, "interval": 1.2,
		"windup": 0.3, "range": 48.0},
	"E01": {"name": "溅色精英", "ranged": false, "hp": 150, "speed": 130.0, "damage": 12, "interval": 1.3,
		"windup": 0.45, "range": 64.0, "splash": 3.0, "elite": true, "push": 50.0, "kb": 0.5},
	"E02": {"name": "黑色精英", "ranged": true, "hp": 200, "speed": 70.0, "damage": 8, "interval": 1.6,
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
## 一局的路线：每一步从列表里随机选一个房间，一局之内不变。梯度 2 的房间开岔路通向 S，
## 从 S 的出口出来接着走梯度 3。各 Boss 可在末尾测试房选择。
enum Encounter { NORMAL, TRIANGLE, RING, VINE, CORE }

const TEST_ROOM := "TEST"
const RUN := [["1"], ["2"], ["1A", "1B"], ["2B", "2C"], ["3A", "3C"], [TEST_ROOM]]
const BRANCH_ROOM := "S"
const TEST_BUCKETS := {
	Encounter.NORMAL: [[5, 3, "R", 40, 0], [5, 13, "G", 40, 0], [18, 13, "B", 40, 0]],
	Encounter.TRIANGLE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "B", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.RING: [[5, 3, "G", 40, 0], [5, 13, "G", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.VINE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "B", 40, 0], [20, 13, "R", 40, 0]],
	Encounter.CORE: [[4, 3, "R", 40, 0], [4, 13, "B", 40, 0], [20, 3, "G", 40, 0],
		[20, 13, "R", 40, 0], [12, 2, "B", 40, 0], [12, 14, "G", 40, 0]],
}

const ROOMS := [
	{
		"id": "1", "name": "红色", "group": "教学", "tier": 0, "checkpoint": true,
		"desc": "固定教学房。打掉木桩学攻击 → 白色打白色几乎没伤害，红桶随白色敌人一起出现 → 拿红桶解锁红色 → 按左 Shift 切红打绿 → 躲在掩体后躲子弹。",
		"cover": [[15, 11, 2, 2], [9, 7, 1, 2]], "pigments": [0, 0, 0], "next_wave": 0, "drop": 1.0,
		"buckets": [[5, 12, "R", 100, 0]], "weapons": [],
		"gates": {2: "R"},
		"gate_hints": {2: "③ 去左下角拿红色颜料桶，解锁红色"},
		"hints": {0: "① 打掉木桩：WASD 移动，鼠标瞄准，左键攻击",
			1: "② 白色打白色几乎没伤害。去左下角拿红色颜料桶，再按左 Shift 换成红色",
			2: "④ 按左 Shift 切成红色，红克绿",
			3: "⑤ 躲到掩体后面，躲开枪手的子弹"},
		"groups": [
			{"type": "T01", "color": "W", "beh": "静止", "members": [[5, 4]], "wave": 0},
			{"type": "M01", "color": "W", "beh": "游荡", "members": [[12, 5], [12, 11]], "wave": 1, "r": 2},
			{"type": "M02", "color": "G", "beh": "游荡", "members": [[17, 4], [18, 9]], "wave": 2, "r": 2},
			{"type": "M03", "color": "G", "beh": "据守", "members": [[21, 12.5]], "wave": 3, "f": 180},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[21, 4]], "wave": 3},
		],
	},
	{
		"id": "2", "name": "绿色和蓝色", "group": "教学", "tier": 0,
		"desc": "固定教学房，补完三色克制：拿绿桶 → 切绿打蓝 → 拿蓝桶 → 切蓝打红 → 绿、蓝两色混战，练习来回切。",
		"cover": [[11, 3, 2, 2], [11, 11, 2, 2]], "pigments": [100, 0, 0], "next_wave": 0, "drop": 1.0,
		"labels": [[5.6, 8.3, "红克绿 · 绿克蓝 · 蓝克红"]],
		"buckets": [[4, 3, "G", 100, 0], [4, 13, "B", 100, 1]], "weapons": [],
		"gates": {1: "G", 2: "B"},
		"gate_hints": {1: "① 去左上角拿绿色颜料桶，解锁绿色", 2: "③ 去左下角拿蓝色颜料桶，解锁蓝色"},
		"hints": {1: "② 绿克蓝：按左 Shift 切成绿色", 2: "④ 蓝克红：切成蓝色",
			3: "⑤ 绿、蓝敌人一起来：红打绿，绿打蓝"},
		"groups": [
			{"type": "M02", "color": "B", "beh": "游荡", "members": [[16, 4], [17, 11]], "wave": 1, "r": 2},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 4], [21, 12]], "wave": 2},
			{"type": "M02", "color": "G", "beh": "追击", "members": [[21, 8], [19, 13.5]], "wave": 3},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[21.5, 2.5]], "wave": 3, "f": 180},
		],
	},
	{
		"id": "1A", "name": "四柱", "group": "梯度 1", "tier": 1, "checkpoint": true,
		"desc": "梯度 1 · 四柱。2 波，每波 3–4 只，一波清完才刷下一波。第 2 波第一次出现黑色小怪。三色桶各一个，入口有剑和散弹枪可换。",
		"cover": LAYOUT_A, "pigments": [100, 100, 100], "next_wave": 0, "drop": 1.0,
		"buckets": [[12, 1.5, "R", 40, 0], [12, 14.5, "G", 40, 0], [12, 8, "B", 40, 0]],
		"weapons": [[3.5, 4, "sword"], [3.5, 12, "shotgun"]],
		"hints": {2: "黑色敌人：没有克制色，被它打中伤害翻倍"},
		"groups": [
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 5], [21, 11]], "wave": 1},
			{"type": "M03", "color": "G", "beh": "据守", "members": [[19, 4]], "wave": 1, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[20, 8]], "wave": 2},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[22, 1.5], [22, 14.5]], "wave": 2},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[19, 12]], "wave": 2, "f": 180},
		],
	},
	{
		"id": "1B", "name": "中墙", "group": "梯度 1", "tier": 1, "checkpoint": true,
		"desc": "梯度 1 · 中墙。2 波，每波 3–4 只，一波清完才刷下一波。第 2 波红枪手守墙右端，黑色小怪和蓝刀兵分两路冲。三色桶各一个，有剑和散弹枪可换。",
		"cover": LAYOUT_B, "pigments": [100, 100, 100], "next_wave": 0, "drop": 1.0,
		"buckets": [[2, 13, "R", 40, 0], [12, 5.5, "G", 40, 0], [12, 10.5, "B", 40, 0]],
		"weapons": [[6, 1.5, "sword"], [6, 14.5, "shotgun"]],
		"hints": {2: "黑色敌人：没有克制色，被它打中伤害翻倍"},
		"groups": [
			{"type": "M02", "color": "G", "beh": "追击", "members": [[20, 4], [20, 13.5]], "wave": 1},
			{"type": "M02", "color": "R", "beh": "游荡", "members": [[16, 2]], "wave": 1, "r": 2},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[17.5, 6], [17.5, 10]], "wave": 2, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[22, 8]], "wave": 2},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[12, 14.5]], "wave": 2},
		],
	},
	{
		"id": "2B", "name": "中墙", "group": "梯度 2", "tier": 2, "branch": true,
		"desc": "梯度 2 · 中墙。3 波，每波 4–5 只，上一波剩 1 只就刷下一波。溅色精英登场：被它砍中会变成蓝色 3 秒，旁边的绿枪手专打蓝色。只有红、绿两个桶，掉落 ×0.75，进房颜料 75。",
		"cover": LAYOUT_B, "pigments": [75, 75, 75], "next_wave": 1, "drop": 0.75,
		"buckets": [[2, 13, "R", 40, 0], [12, 10.5, "G", 40, 0]], "weapons": [],
		"hints": {2: "溅色精英：被它砍中会变成它的颜色，3 秒不能换色"},
		"groups": [
			{"type": "M02", "color": "R", "beh": "追击", "members": [[21, 3], [21, 13.5]], "wave": 1},
			{"type": "M05", "color": "G", "beh": "风筝", "members": [[20, 8]], "wave": 1, "r": 6},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[12, 1.5]], "wave": 1},
			{"type": "E01", "color": "B", "beh": "巡逻", "members": [[18, 11]], "wave": 2, "route": WALL_RING, "loop": true},
			{"type": "M03", "color": "G", "beh": "据守", "members": [[17.5, 6], [12, 5.5]], "wave": 2, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[22, 8]], "wave": 2},
			{"type": "M04", "color": "R", "beh": "巡逻", "members": [[6, 11]], "wave": 3, "route": WALL_RING, "loop": true},
			{"type": "M06", "color": "G", "beh": "据守", "members": [[17.5, 6], [17.5, 10]], "wave": 3, "f": 180},
			{"type": "M07", "color": "K", "beh": "包抄", "members": [[12, 14.5]], "wave": 3, "route": [[12, 14.5], [4, 13], [3, 9]]},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[22, 1.5]], "wave": 3},
		],
	},
	{
		"id": "2C", "name": "回廊", "group": "梯度 2", "tier": 2, "branch": true,
		"desc": "梯度 2 · 回廊。3 波，每波 4–5 只，上一波剩 1 只就刷下一波。第 2 波红色溅色精英绕外圈，守在缺口的蓝枪手专打被染红的玩家。只有蓝、绿两个桶，掉落 ×0.75，进房颜料 75。",
		"cover": LAYOUT_C, "pigments": [75, 75, 75], "next_wave": 1, "drop": 0.75,
		"buckets": [[2, 2, "B", 40, 0], [22, 14.5, "G", 40, 0]], "weapons": [],
		"hints": {2: "溅色精英：被它砍中会变成它的颜色，3 秒不能换色"},
		"groups": [
			{"type": "M02", "color": "B", "beh": "巡逻", "members": [[5, 2.5], [19, 13.5]], "wave": 1, "route": OUTER, "loop": true},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[12, 8]], "wave": 1, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[21, 8]], "wave": 1},
			{"type": "E01", "color": "R", "beh": "巡逻", "members": [[19, 2.5]], "wave": 2, "route": OUTER, "loop": true},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[12, 5.5], [12, 10.5]], "wave": 2, "f": 90},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[22, 14.5], [22, 1.5]], "wave": 2},
			{"type": "M05", "color": "G", "beh": "风筝", "members": [[4, 3], [20, 13]], "wave": 3, "r": 6},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[12, 1.5], [12, 14.5]], "wave": 3},
			{"type": "M04", "color": "G", "beh": "包抄", "members": [[21, 8]], "wave": 3, "route": [[21, 8], [19, 2.5], [5, 2.5], [4, 8]]},
		],
	},
	{
		"id": "3A", "name": "四柱", "group": "梯度 3", "tier": 3, "checkpoint": true,
		"desc": "梯度 3 · 四柱。3 波，每波 5–6 只，上一波剩 2 只就刷下一波，前后两波会叠在一起。第 2 波绿色溅色精英 + 红枪手；第 3 波黑色精英。只有 1 个蓝桶，掉落 ×0.5，进房颜料 50。",
		"cover": LAYOUT_A, "pigments": [50, 50, 50], "next_wave": 2, "drop": 0.5,
		"buckets": [[2, 14, "B", 40, 0]], "weapons": [],
		"hints": {2: "溅色精英 + 护卫", 3: "黑色精英：没有克制色，散射子弹"},
		"groups": [
			{"type": "M04", "color": "B", "beh": "巡逻", "members": [[4, 1.5], [20, 14.5]], "wave": 1, "route": [[4, 1.5], [20, 1.5], [20, 14.5], [4, 14.5]], "loop": true},
			{"type": "M05", "color": "R", "beh": "风筝", "members": [[21, 8]], "wave": 1, "r": 6},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[12, 1.5], [12, 14.5]], "wave": 1},
			{"type": "E01", "color": "G", "beh": "追击", "members": [[21, 8]], "wave": 2},
			{"type": "M03", "color": "R", "beh": "据守", "members": [[19, 4], [19, 12]], "wave": 2, "f": 180},
			{"type": "M04", "color": "G", "beh": "包抄", "members": [[12, 1.5]], "wave": 2, "route": [[12, 1.5], [3, 1.5], [3, 6]]},
			{"type": "M07", "color": "K", "beh": "包抄", "members": [[12, 14.5]], "wave": 2, "route": [[12, 14.5], [3, 14.5], [3, 10]]},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[22, 14.5]], "wave": 2},
			{"type": "E02", "color": "K", "beh": "据守", "members": [[20, 8]], "wave": 3, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[21, 3], [21, 13]], "wave": 3},
			{"type": "M05", "color": "B", "beh": "风筝", "members": [[12, 8]], "wave": 3, "r": 6},
			{"type": "M02", "color": "B", "beh": "追击", "members": [[12, 1.5], [12, 14.5]], "wave": 3},
		],
	},
	{
		"id": "3C", "name": "回廊", "group": "梯度 3", "tier": 3, "checkpoint": true,
		"desc": "梯度 3 · 回廊。3 波，每波 5–6 只，上一波剩 2 只就刷下一波。第 2 波蓝色溅色精英绕外圈、绿枪手守左右缺口；第 3 波黑色精英躲在方框中央。只有 1 个绿桶，掉落 ×0.5，进房颜料 50。",
		"cover": LAYOUT_C, "pigments": [50, 50, 50], "next_wave": 2, "drop": 0.5,
		"buckets": [[2, 2, "G", 40, 0]], "weapons": [],
		"hints": {2: "溅色精英 + 护卫", 3: "黑色精英：没有克制色，散射子弹"},
		"groups": [
			{"type": "M04", "color": "R", "beh": "巡逻", "members": [[5, 2.5], [19, 13.5]], "wave": 1, "route": OUTER, "loop": true},
			{"type": "M05", "color": "G", "beh": "据守", "members": [[12, 8]], "wave": 1, "f": 180},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[21, 3], [21, 13]], "wave": 1},
			{"type": "E01", "color": "B", "beh": "巡逻", "members": [[19, 2.5]], "wave": 2, "route": OUTER, "loop": true},
			{"type": "M03", "color": "G", "beh": "据守", "members": [[9.5, 8], [14.5, 8]], "wave": 2, "f": 180},
			{"type": "M02", "color": "B", "beh": "包抄", "members": [[21, 8]], "wave": 2, "route": [[21, 8], [19, 13.5], [5, 13.5], [4, 9]]},
			{"type": "M07", "color": "K", "beh": "追击", "members": [[12, 1.5], [12, 14.5]], "wave": 2},
			{"type": "E02", "color": "K", "beh": "据守", "members": [[12, 8]], "wave": 3, "f": 180},
			{"type": "M06", "color": "R", "beh": "据守", "members": [[12, 5.5], [12, 10.5]], "wave": 3, "f": 90},
			{"type": "M02", "color": "R", "beh": "追击", "members": [[22, 1.5], [22, 14.5]], "wave": 3},
			{"type": "M07", "color": "K", "beh": "包抄", "members": [[21, 8]], "wave": 3, "route": [[21, 8], [19, 2.5], [5, 2.5], [4, 7]]},
		],
	},
	{
		"id": "S", "name": "黑色宝库", "group": "岔路", "tier": 0,
		"desc": "岔路房间。黑色精英守着宝库，两只蓝枪手掩护。设计里用三棱镜的光让它破防，这一版还没有三棱镜，只能硬打。",
		"cover": [[11, 9, 2, 2], [5, 11, 2, 2]], "pigments": [75, 75, 75], "next_wave": 0, "drop": 0.75,
		"buckets": [], "weapons": [],
		"hints": {1: "黑色精英：没有克制色"},
		"groups": [
			{"type": "E02", "color": "K", "beh": "警戒", "members": [[18, 6]], "wave": 1, "f": 180},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[16, 2], [21, 10]], "wave": 1, "f": 180},
		],
	},
	{
		"id": TEST_ROOM, "name": "敌人测试房", "group": "末尾测试", "tier": 4, "checkpoint": true,
		"desc": "无障碍房间。用菜单下方的遭遇选择复测普通敌人、赤焰三角或潮汐圆环。",
		"cover": [], "pigments": [75, 75, 75], "next_wave": 0, "drop": 1.0,
		"weapons": [[4, 5, "sword"], [4, 11, "automatic"]],
		"groups": [
			{"type": "M02", "color": "G", "beh": "追击", "members": [[16, 6], [16, 10]], "wave": 1},
			{"type": "M03", "color": "B", "beh": "据守", "members": [[20, 8]], "wave": 1, "f": 180},
		],
	},
]


static func index_of(id: String) -> int:
	for index in range(ROOMS.size()):
		if ROOMS[index]["id"] == id:
			return index
	return -1
