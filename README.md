# 2D 射击冒险原型实验室

用 Godot 研究俯视 2D 射击冒险的操作手感与战斗机制。当前版本为 **0.2.1**，可在一张带掩体的场地中与随机刷新的近战和远程敌人交战。原型范围见 [开发计划](dev_log/dev_plan_v0.2.0_首个可玩原型.md)。

## 打开工程

在工作区提供的 Godot 4.7.2 项目管理器中导入 [godot/project.godot](godot/project.godot)，按 F5 开始。

WASD 移动，鼠标瞄准，按住左键连续射击，点击右键近战，阵亡后按 R 重开。橙色菱形是近战敌人，粉色方块是远程敌人。障碍物可挡住子弹并隔开近战。

按 Esc 暂停并调整倍率，包括敌人移速、攻速、最大生命、伤害，以及玩家射击和近战伤害。再次按 Esc 或点「继续」应用设置。倍率以各角色的场景参数为基准，按 R 重开会保留，可在菜单中恢复默认。

在编辑器中可选中主场景根节点调整刷新间隔、数量上限与敌人类型。玩家和敌人的移动速度、血量、攻击间隔和伤害可在各自场景的检查器中调整。

## 验证

在项目根目录运行以下命令，依次导入工程、启动主场景并执行战斗集成检查。

```powershell
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --editor --import
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --quit-after 240
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --fixed-fps 60 --script res://tests/combat_smoke.gd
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
