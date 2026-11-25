# 2D 射击冒险原型实验室

用 Godot 研究俯视 2D 射击冒险的操作手感与战斗机制。当前实验版本为 **0.4.9**，改善设置技能时的刷怪类型提示。详见 [敌人行为状态机开发案](dev_log/dev_plan_v0.4.7_敌人行为状态机.md)和 [颜料与武器实验关卡开发案](dev_log/dev_plan_v0.4.0-v0.4.3_颜料与武器实验关卡.md)。

## 打开工程

在工作区提供的 Godot 4.7.2 项目管理器中导入 [godot/project.godot](godot/project.godot)，按 F5 进入 [颜料实验](godot/scenes/pigment_experiment.tscn)。

- WASD 移动、鼠标瞄准、左键攻击、E 交换武器、左 Shift 换色、Esc 暂停，阵亡后按 R 重开。
- 开局持小刀。场地下方从左到右摆放小刀、剑、手枪、自动枪和散弹枪。靠近可看见耗料提示，按 E 换装，旧武器留在交换点。自动枪支持按住左键连射，其余武器逐次点击。
- 默认白色开局，红、绿、蓝三槽各 100 点。左 Shift 在红、绿、蓝之间循环，跳过空槽。角色周围的三色弧显示各色颜料余量，当前颜色加亮，金色外圈显示 0.5 秒换色冷却。彩色攻击或同色防御会扣颜料，耗尽立即回白。余量不足时，最后一次攻击仍保留原色与完整伤害。
- 同色受击扣光颜料会触发破韧，回白并沿受击方向击退最多 96 px，默认硬直 0.5 秒。虚弱默认持续 3 秒，受伤 ×1.5，输出 ×0.75。破韧有扩散环，角色头顶显示虚弱倒计时。
- 敌人白边表示被当前玩家颜色克制，带浅边的黑色描边表示克制玩家。命中时敌人头顶显示攻击颜色和结算伤害，按克制、平级、被克制分别使用大、中、小字号。
- 敌人头顶的进度条随剩余蓄力时间缩短，普通攻击、冲刺和变色分别使用暖白、橙和淡紫。冲刺沿实际移动轨迹留下橙色弧形拖尾，成功变色时从原地扩散新颜色的圆环。
- 红、绿、蓝小怪的掉落补 8 点对应颜料，并默认恢复 25 点生命。场地上方的补给区每种颜色有两桶，每桶补 40 点颜料。

## 实验设置

- **怪物生成**：随机无限刷新按左栏的间隔、数量上限和敌人类型生成。固定批次在右栏分别设置五色近战和远程，合计最多 20 只，达到上限后输入会直接受限。点「生成一批」再点「继续」，每批都从地图右侧标出的区域生成。近战为带描边的三角形，远程为方形。
- **清场与补给**：「清除场上所有怪物」也会移除敌弹，随机模式继续后仍会按计时刷新。「清除掉落物」保留颜料桶。「补充燃料」补满玩家三色颜料，生命和当前颜色保持原值。三个操作在暂停中立即执行。
- **数值参数**：向下滚动可调整玩家生命、颜料、换色、破韧和虚弱，敌人速度、攻速、前摇和射程，武器数值、弹速、掉落、伤害倍率及场地设置。
- **敌人行为**按出生颜色及远近战类型选择预设，并调整警戒、游荡、攻击后追击及技能条件。默认近战持续追击，远程就位射击，两种技能关闭。近战冲刺默认蓄力 1 秒、结束后晕厥 0.5 秒。变色默认蓄力 2 秒，以完成时的玩家颜色选择克制色。行为改动从下一只新生成的敌人起生效。
- **单独测试技能**：行为页默认选择红色近战，并提示当前生成设置是否包含所选类型。可在固定批次中只选一只对应颜色与类型的敌人，启用技能并设为 100%，然后重开。概率仍受距离、视线和冷却条件约束。测试变色时，提前用 Shift 换为红、绿或蓝。
- **恢复默认**重置三页编辑值，**继续**应用即时参数并回到当前战斗，**重开**应用全部参数并重置玩家和场地。初始颜料、首刷延迟和障碍物开关在重开时应用。

## 对照场景

在 Godot 打开 [原型对照场景](godot/scenes/main.tscn) 后按 F6，可复测 v0.3.1 的地面换色、左键射击、右键近战、回血、金币掉落和原有倍率菜单。

## 验证

在项目根目录运行以下命令，依次导入工程、启动主场景并执行战斗集成检查。

```powershell
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --editor --import
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --quit-after 240
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/combat_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/loot_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/pigment_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/weapon_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/experiment_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/guard_break_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/enemy_behavior_smoke.gd
```

## 目录

| 路径 | 用途 |
| --- | --- |
| `godot/scenes/` | 主场景和后续玩法场景 |
| `godot/scripts/` | 玩法脚本 |
| `godot/assets/` | 图形、音效等素材 |
| `godot/resources/` | 游戏参数与 Godot 资源 |
| `godot/tests/` | 主场景战斗集成检查 |
| `dev_log/` | 开发计划与版本日志 |
| `docs/` | 长期保留的设计与研究记录 |
| `tmp/` | 本地调试产物，由 Git 忽略 |
