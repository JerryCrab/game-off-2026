# COLORFORT · Game Off 2026 参赛作品

**COLORFORT** 是一款使用 Godot 制作的俯视角 2D 射击冒险游戏，参与以 **SHIFT** 为主题的 **Game Off 2026**。玩家用 Shift 切换颜色，利用红克绿、绿克蓝、蓝克红的规则迎战怪群与 Boss。主线通关后可继续挑战无尽模式。

当前工程版本为 **0.6.57**。

## 目录

| 路径 | 用途 |
| --- | --- |
| [godot/](godot/) | Godot 工程，包含场景、脚本、配置和游戏资源 |
| [godot/tests/](godot/tests/) | 自动化冒烟测试 |
| [docs/](docs/) | 项目文档与 [Web 导出说明](docs/Web导出.md) |
| [dev_log/](dev_log/) | 开发计划和版本日志 |

## 打开工程

用 **Godot 4.7.2** 导入 [godot/project.godot](godot/project.godot)，按 **F5** 从标题页启动游戏。游戏内按 **Esc** 查看操作说明。

## 测试场景

在 Godot 编辑器中打开场景后按 **F6** 单独运行。

- [肉鸽房间](godot/scenes/rogue_demo.tscn) · 测试正式流程的战斗、波次和房间切换。
- [视觉与音效展示](godot/scenes/visual_lab.tscn) · 查看角色、特效、HUD，并试听战斗音效。
- [颜料实验](godot/scenes/pigment_experiment.tscn) · 独立测试换色、武器和敌人生成。
- [早期原型](godot/scenes/main.tscn) · 对照早期战斗与掉落机制。

Windows 下可运行 [headless_tests.bat](headless_tests.bat) 执行无窗口导入与冒烟测试。

## 制作人

- 余乃风辰紫是也
- 亦凛
