# 2D 射击冒险原型实验室

用 Godot 研究俯视 2D 射击冒险的操作手感与战斗机制。当前实验版本为 **0.3.1**，在带掩体的场地中测试换色、颜色克制与敌人掉落。颜色规则与验收条件见 [颜色克制实验开发计划](dev_log/dev_plan_v0.3.0_颜色克制实验.md)。

## 打开工程

在工作区提供的 Godot 4.7.2 项目管理器中导入 [godot/project.godot](godot/project.godot)，按 F5 开始。

WASD 移动，鼠标瞄准，按住左键连续射击，点击右键近战，阵亡后按 R 重开。菱形是近战敌人，方块是远程敌人，填充颜色表示各自的克制属性。障碍物可挡住子弹并隔开近战。

玩家开局是白色，走入任一地面色区即可换色，离开后保留颜色。红克绿、绿克蓝、蓝克红。顺克伤害为 2×，同色为 0.5×，逆克为 0×，白色出手和受击均为 1×。子弹保留发射时的颜色，命中时按目标当时的颜色结算。

按 Esc 暂停，可调整敌人刷新间隔、场上数量上限和敌人类型（混合、仅近战、仅远程），也可调整原有战斗倍率。再次按 Esc 或点「继续」应用设置。更改间隔会重新开始本次倒计时，类型和上限约束后续刷新，场上敌人继续战斗。阵亡后按 R 重开会保留设置，可在菜单中恢复默认。

主场景根节点的刷新设置用于游戏初始值和菜单的「恢复默认」。玩家和敌人的移动速度、血量、攻击间隔和伤害可在各自场景的检查器中调整，暂停菜单的战斗倍率以这些参数为基准。

敌人死亡后有概率掉落回血道具或金币，靠近即可拾取。满血时会保留回血道具，金币数量显示在 HUD 上，重开清零。Esc 菜单可调整总掉落概率、掉落中的回血道具占比、单次回血量和每枚金币价值。同一次运行中，重开会保留这些设置。

## 验证

在项目根目录运行以下命令，依次导入工程、启动主场景并执行战斗集成检查。

```powershell
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --editor --import
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --quit-after 240
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/combat_smoke.gd
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/loot_smoke.gd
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
