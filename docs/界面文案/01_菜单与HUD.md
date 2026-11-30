# 菜单与 HUD

[返回文案索引](README.md)



## [project.godot](../../godot/project.godot)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [13](../../godot/project.godot#L13) | config/name | `2D 射击冒险原型实验室` |


## [main.tscn](../../godot/scenes/main.tscn)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [63](../../godot/scenes/main.tscn#L63) | text | `生命  100 / 100` |
| [79](../../godot/scenes/main.tscn#L79) | text | `颜色  白` |
| [86](../../godot/scenes/main.tscn#L86) | text | `金币  0` |
| [100](../../godot/scenes/main.tscn#L100) | text | `WASD 移动    鼠标瞄准    左键射击    右键近战    Esc 暂停` |
| [157](../../godot/scenes/main.tscn#L157) | text | `本轮结束` |
| [164](../../godot/scenes/main.tscn#L164) | text | `按 R 重开` |


## [color_wheel.gd](../../godot/scripts/color_wheel.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [96](../../godot/scripts/color_wheel.gd#L96) | _draw_wheel | `未解锁` |
| [98](../../godot/scripts/color_wheel.gd#L98) | _draw_wheel | `不耗颜料` |
| [102](../../godot/scripts/color_wheel.gd#L102) | _draw_wheel | `空` |
| [107](../../godot/scripts/color_wheel.gd#L107) | _draw_wheel | `保持当前颜色` |
| [108](../../godot/scripts/color_wheel.gd#L108) | _draw_wheel | `鼠标移到格子上选择` |
| [111](../../godot/scripts/color_wheel.gd#L111) | _draw_wheel | `色` |
| [114](../../godot/scripts/color_wheel.gd#L114) | _draw_wheel | `打黑色 ×1 · 不耗颜料` |
| [116](../../godot/scripts/color_wheel.gd#L116) | _draw_wheel | `红克绿` |
| [118](../../godot/scripts/color_wheel.gd#L118) | _draw_wheel | `绿克蓝` |
| [120](../../godot/scripts/color_wheel.gd#L120) | _draw_wheel | `蓝克红` |
| [123](../../godot/scripts/color_wheel.gd#L123) | _draw_wheel | `子弹时间 · 鼠标指向选择 · 松开 Shift 确认` |


## [combat_color.gd](../../godot/scripts/combat_color.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [14](../../godot/scripts/combat_color.gd#L14) | 定义 | `白` |
| [14](../../godot/scripts/combat_color.gd#L14) | 定义 | `红` |
| [14](../../godot/scripts/combat_color.gd#L14) | 定义 | `绿` |
| [14](../../godot/scripts/combat_color.gd#L14) | 定义 | `蓝` |
| [14](../../godot/scripts/combat_color.gd#L14) | 定义 | `黑` |


## [rogue_display_menu.gd](../../godot/scripts/rogue_display_menu.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [55](../../godot/scripts/rogue_display_menu.gd#L55) | _ready | `显示设置` |
| [61](../../godot/scripts/rogue_display_menu.gd#L61) | _ready | `显示模式` |
| [64](../../godot/scripts/rogue_display_menu.gd#L64) | _ready | `窗口化` |
| [65](../../godot/scripts/rogue_display_menu.gd#L65) | _ready | `当前显示器全屏` |
| [68](../../godot/scripts/rogue_display_menu.gd#L68) | _ready | `窗口宽度` |
| [69](../../godot/scripts/rogue_display_menu.gd#L69) | _ready | `窗口高度` |
| [73](../../godot/scripts/rogue_display_menu.gd#L73) | _ready | `应用并预览` |
| [77](../../godot/scripts/rogue_display_menu.gd#L77) | _ready | `返回` |
| [130](../../godot/scripts/rogue_display_menu.gd#L130) | open | `显示器可用窗口区域 %d × %d px` |
| [159](../../godot/scripts/rogue_display_menu.gd#L159) | _apply_edits | `已应用 · 战斗使用原有逻辑像素` |
| [230](../../godot/scripts/rogue_display_menu.gd#L230) | _save_preferences | `已预览 · 当前环境无法保存显示偏好` |


## [rogue_hud.gd](../../godot/scripts/rogue_hud.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [60](../../godot/scripts/rogue_hud.gd#L60) | _ready | `玩家状态` |
| [67](../../godot/scripts/rogue_hud.gd#L67) | _ready | `武器` |
| [82](../../godot/scripts/rogue_hud.gd#L82) | _ready | `强化与遗物` |
| [83](../../godot/scripts/rogue_hud.gd#L83) | _ready | `暂无强化` |
| [154](../../godot/scripts/rogue_hud.gd#L154) | refresh_player | `生命   %s / %d` |
| [161](../../godot/scripts/rogue_hud.gd#L161) | refresh_player | `当前颜色   ` |
| [175](../../godot/scripts/rogue_hud.gd#L175) | refresh_player | `移速  %s px/s` |
| [177](../../godot/scripts/rogue_hud.gd#L177) | refresh_player | `\n攻击时移速  %s px/s` |
| [178](../../godot/scripts/rogue_hud.gd#L178) | refresh_player | `攻击力  %s` |
| [180](../../godot/scripts/rogue_hud.gd#L180) | refresh_player | ` / 颗 · %d 颗` |
| [181](../../godot/scripts/rogue_hud.gd#L181) | refresh_player | `攻击间隔  %s s` |
| [183](../../godot/scripts/rogue_hud.gd#L183) | refresh_player | `\n攻击前摇  %s 秒` |
| [190](../../godot/scripts/rogue_hud.gd#L190) | refresh_player | `%s  %.1f 秒` |
| [347](../../godot/scripts/rogue_hud.gd#L347) | _draw_route | `终` |

| [350](../../godot/scripts/rogue_hud.gd#L350) | _draw_route | `无尽第 %d 大关` |

## [rogue_pause_menu.gd](../../godot/scripts/rogue_pause_menu.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [39](../../godot/scripts/rogue_pause_menu.gd#L39) | _ready | `操作说明` |
| [40](../../godot/scripts/rogue_pause_menu.gd#L40) | _ready | `显示设置` |
| [46](../../godot/scripts/rogue_pause_menu.gd#L46) | _ready | `WASD 移动 · 鼠标瞄准 · 左键攻击\nE 拾取武器 · 在奖励弹窗中选择能力\n数字键或滚轮切换武器 · 长按 Tab 打开武器轮盘\n左 Shift 单击换色、双击回白、长按打开换色轮盘\n阵亡后按 R 回到存档点` |
| [58](../../godot/scripts/rogue_pause_menu.gd#L58) | _ready | `测试配置` |
| [59](../../godot/scripts/rogue_pause_menu.gd#L59) | _ready | `返回标题界面` |
| [60](../../godot/scripts/rogue_pause_menu.gd#L60) | _ready | `继续` |


## [weapon_wheel.gd](../../godot/scripts/weapon_wheel.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [92](../../godot/scripts/weapon_wheel.gd#L92) | _draw_wheel | ` · 特殊` |
| [95](../../godot/scripts/weapon_wheel.gd#L95) | _draw_wheel | `保持当前武器` |
| [99](../../godot/scripts/weapon_wheel.gd#L99) | _draw_wheel | `子弹时间 · 鼠标指向选择 · 松开 Tab 确认` |

## [front_page.gd](../../godot/scripts/front_page.gd)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [43](../../godot/scripts/front_page.gd#L43) | _ready | `感谢游玩` |
| [8](../../godot/scripts/front_page.gd#L8) | TITLE | `COLORFORT` |
| [43](../../godot/scripts/front_page.gd#L43) | _ready | `无尽挑战结束` |
| [50](../../godot/scripts/front_page.gd#L50) | _ready | `到达第 %d 大关 · 第 %d/5 小关` |
| [64](../../godot/scripts/front_page.gd#L64) | _ready | `回到标题界面` |
| [66](../../godot/scripts/front_page.gd#L66) | _ready | `继续游玩` |
| [69](../../godot/scripts/front_page.gd#L69) | _ready | `再来一把` |
| [73](../../godot/scripts/front_page.gd#L73) | _ready | `进入游戏` |
| [74](../../godot/scripts/front_page.gd#L74) | _ready | `设置` |
| [75](../../godot/scripts/front_page.gd#L75) | _ready | `退出游戏` |
| [70](../../godot/scripts/front_page.gd#L70) | _ready | `制作人名单` |
| [107](../../godot/scripts/front_page.gd#L107) | _build_credits | `制作人名单` |
| [112](../../godot/scripts/front_page.gd#L112) | _build_credits | `返回` |

## [credits.tres](../../godot/resources/credits.tres)

| 行 | 位置 | 当前中文原文 |
| --- | --- | --- |
| [4](../../godot/resources/credits.tres#L4) | data | `余乃风辰紫是也` |
| [4](../../godot/resources/credits.tres#L4) | data | `亦凛` |
