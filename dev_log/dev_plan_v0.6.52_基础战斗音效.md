# v0.6.52 基础战斗音效开发计划

- 日期：2026-12-01
- 基线：`experiment/color-combat`，v0.6.51
- 状态：按本方案实施，音量设置已纳入本版。实际素材及验证见[开发日志](2026-12-01_v0.6.52_战斗音效与音量设置.md)。
- 估算：约半天，包含选听、接入和混音验证。首轮目标为约 10 个短音效文件。

## 素材与实现方式

项目及外部资源目录中未找到现成音频，战斗脚本也还没有音频播放器或总线。Godot 4.7.2 自带 WAV 导入、播放、混音和轻微随机变调。它也能用脚本实时合成声音，短音效首版采用预先导出的 WAV，方便快速试听、替换和混音。[Godot 音频导入](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_audio_samples.html) · [随机音效](https://docs.godotengine.org/en/4.7/classes/class_audiostreamrandomizer.html) · [脚本合成](https://docs.godotengine.org/en/4.7/classes/class_audiostreamgenerator.html)

| 来源 | 首轮用法 |
| --- | --- |
| [Kenney Sci-fi Sounds](https://kenney.nl/assets/sci-fi-sounds) | CC0。先选电子枪声、较厚的散弹声、蓄力提示和激光释放声。 |
| [Kenney Impact Sounds](https://kenney.nl/assets/impact-sounds) | CC0。先选玩家受伤和普通命中的短冲击声。 |
| [Kenney RPG Audio](https://kenney.nl/assets/rpg-audio) | CC0。试听小刀和剑的挥砍，优先选轻短和低沉两种。 |
| [jsfxr](https://sfxr.me/) | 免费浏览器合成并导出 WAV。用来补彩虹枪的短电子音或更易分辨的激光预警音。 |

把入选的 WAV 复制到 `godot/resources/audio/sfx/`，在同目录记录原始文件名、作者、来源与授权。留存自行生成音效的参数，便于复做。素材命名以游戏事件为准，后续替换文件时沿用事件名。

## 第一版声音

| 事件 | 区分方式 | 接入位置 |
| --- | --- | --- |
| 手枪、自动枪、散弹枪、彩虹枪 | 手枪干脆，自动枪更短更轻，散弹枪厚重，彩虹枪带短促电子尾音。 | 在 `player.gd` 的 `_fire_weapon()` 成功发射时，每次攻击触发一次。散弹只响一次，分身和分裂弹不再叠加枪声，彩虹枪最后一发照常响。 |
| 小刀、剑 | 小刀轻短，剑低沉且稍长。旋剑开始用一次提示声。 | 用 `melee_swung` 和 `_start_spin()`。避开每个物理帧触发的旋剑扫击。 |
| 玩家受伤、命中敌人 | 玩家受伤声优先。敌人命中使用较轻的冲击声，连续命中合并播放。 | 玩家从实际伤害结算触发，保留致命伤的提示；敌人按实际承受的伤害触发。格挡、免疫和颜色零伤害走各自已有的视觉反馈。 |
| 激光 | 预警和释放使用两种声音。方阵与虚色之核共用；虚色之核转场的三束同时响一次。 | 方阵与虚色之核在建立预警时播放提示，在预警转为生效时播放释放音。连续各波可分别触发；藤蔓实体不触发激光音。 |

## 播放与验证

1. 在战斗场景放一个随房间释放的播放节点，声音走独立 `SFX` 总线。首版用非定位 `AudioStreamPlayer` 统一播放，避免独立战斗 `SubViewport` 的监听器影响。玩家受伤和激光各用独立声部，枪声和普通命中设并发上限，按需求用 `AudioStreamRandomizer` 做轻微音高变化。后续做定位音时再配置战斗视口的 2D 监听器。[Godot 播放器](https://docs.godotengine.org/en/4.7/classes/class_audiostreamplayer.html) · [Godot 视口监听器](https://docs.godotengine.org/en/4.7/classes/class_viewport.html)
2. 先接入和试听六把武器，再补受伤、命中和激光。清房、死亡、重开、换房、回标题时检查旧声音能及时停下，暂停和恢复依照战斗场景的处理。
3. 用 `headless_tests.bat` 验证导入、启动和事件回归，再开独立窗口试听。验收时能凭声音区分主要武器，散弹和激光不叠声，长时间连射和多怪同场时仍能听见受伤和激光。最后从导出的游戏包复核 WAV 能载入。

首轮做到战斗事件有反馈。配乐、环境声、逐色音效和音量设置可在这批声音验收后再排期。
