# 2D 射击冒险原型实验室

用 Godot 研究俯视 2D 射击冒险的操作手感与战斗机制。当前版本为 **0.1.0**，主场景为空。首个可玩版本 **0.2.0** 的范围见 [开发计划](dev_log/dev_plan_v0.2.0_首个可玩原型.md)。

## 打开工程

在工作区提供的 Godot 4.7.2 项目管理器中导入 [godot/project.godot](godot/project.godot)。按 F5 可运行空主场景。

在项目根目录可用以下命令验证工程加载和主场景启动。

```powershell
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --editor --import
& '..\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --quit-after 3
```

## 目录

| 路径 | 用途 |
| --- | --- |
| `godot/scenes/` | 主场景和后续玩法场景 |
| `godot/scripts/` | 玩法脚本 |
| `godot/assets/` | 图形、音效等素材 |
| `godot/resources/` | 游戏参数与 Godot 资源 |
| `dev_log/` | 开发计划与版本日志 |
| `docs/` | 长期保留的设计与研究记录 |
| `tmp/` | 本地调试产物，由 Git 忽略 |
