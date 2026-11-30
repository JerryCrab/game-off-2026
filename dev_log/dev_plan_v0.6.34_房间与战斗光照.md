# v0.6.34 房间与战斗光照开发方案

- 日期：2026-12-01
- 状态：已实现，见 [v0.6.34 开发日志](2026-12-01_v0.6.34_房间与战斗光照.md)
- 范围：肉鸽主流程及视觉展示关。让房间底色更暗、内侧边框发光，玩家、敌人、子弹产生对应颜色的弱荧光并略微提亮附近地面。颜料、补给桶、武器、普通强化等掉落也带有弱荧光。

## 第一阶段：环境暗部和发光边框

- 在 `rogue_round.gd` 创建的 `BattleViewport/World` 内放置单个 `CanvasModulate`。现在战斗通过独立的 1024×720、带独立 `World2D` 的子视口输出，路线、左栏、右栏、玩家菜单和奖励弹窗在外层 HUD。环境暗色从偏中性的冷灰 `Color(0.56, 0.58, 0.62)` 起调，保留地板纹理和障碍物边缘的辨识度。以地板和掩体为受光层，使用灯的 `range_item_cull_mask` 匹配接收节点的 `light_mask`。必须常亮的轮廓与读数用独立 CanvasItem 和不受光材质，例如刷怪预警、激光预警、伤害数值、Boss 独立红蓝绿区和房门提示。现在地板、门与部分预警合绘在 `rogue_arena.gd` 的同一画布项里，实现时按受光需求拆开绘制入口。 [Godot 2D 光照与阴影](https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html) · [Light2D 接收遮罩](https://docs.godotengine.org/en/stable/classes/class_light2d.html#class-light2d-property-range-item-cull-mask)
- 边框以 `RogueArena.ROOM` 的实际矩形为基准。内侧用 1–2 个逻辑像素的低饱和青白亮线，配 18–28 px 向房间内衰减的软光。使用 `Light_Textures_Tileset/Light_Textures_Tileset/tileset_light_alpha/32x32.png` 上半部的平滑直边和对应内转角，四边旋转复用。直边只沿长度拉伸或平铺，转角独立裁切，按室内边缘对齐，避免接缝和拐角叠亮。边光用不受光的加法材质绘制。门口按现有门框分段，锁定、开启和暗门状态继续由原色表达，未显形暗门使用普通边光覆盖。原图为 704×928，经原作者页面核对后裁切所需的两个图块，与来源和使用说明一并入库。[PixelFranek 的 Light Textures Tileset](https://pixelfranek.itch.io/light-tileset) [CanvasItemMaterial](https://docs.godotengine.org/en/stable/classes/class_canvasitemmaterial.html)

## 第二阶段：玩家、敌人与子弹的局部光

- 复用项目内的 `godot/resources/vfx/light-particle-pack-v1/radial_soft_256.png` 作为 `PointLight2D` 的柔光贴图。现有角色背光和玩家发光动画继续承担轮廓提示；点光只负责地面和掩体的提亮。光色由实体实际显示颜色派生，红绿蓝跟随换色，白色用中性白，黑色用很弱的冷灰紫沿边光保留暗核。双色 Boss 保留分区色做近身光晕，点光先按当前主色或镀层色给单个灯位，具体命中颜色仍由现有战斗逻辑读取。彩虹枪弹沿用当前飞行态视觉色，命中后依现有判定变色。 [PointLight2D](https://docs.godotengine.org/en/stable/classes/class_pointlight2d.html)
- 每颗子弹在现有弹体、尾迹之外附带一小团柔光。可用 `light-particle-pack-v1/glows/particle_soft_round_256.png` 配合共享的低透明加法材质，绘制层在地面之上、弹体和关键预警之下，近距离高速弹仍要看得清。真实点光使用固定容量的节点池，优先常驻玩家一盏，其后给 Boss 或精英、附近普通敌人和少量最接近玩家的弹丸。超出池容量的实体保留近身加法光斑，仍能看见地面局部提亮。选灯保持短暂的黏滞时间或淡入淡出，减少弹幕中抢占时闪烁。初版关闭灯的实时阴影，后续用实际掩体多边形评估是否值得给玩家灯加遮挡。 [Godot 加法贴图与动态灯光](https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html#using-additive-sprites-as-a-faster-alternative-to-2d-lights)

| 发光对象 | 柔光贴图起始直径（逻辑像素） | 初始亮度参数 |
| --- | --- | --- |
| 玩家 | 120–150 | `PointLight2D.energy` 0.35–0.50 |
| 小怪 | 70–95 | `energy` 0.16–0.28 |
| 精英和 Boss | 110–160 | `energy` 0.22–0.38 |
| 子弹 | 24–36 | 加法贴图 alpha 0.08–0.16，获得点光时用同量级的低能量并同时减淡贴图 |
| 掉落 | 57–82 | 颜料用自身颜色，普通武器用淡白，稀有武器用金色，普通强化用青色；统一用柔光贴图，不占灯位 |

这些是调试起点，直径按贴图绘制范围计算，实际可见半径由衰减曲线决定。沿用当前 GL Compatibility，用内置画布光照和叠加贴图在视觉展示关对比暗度、颜色和强弱。

## 第三阶段：接入与验收

1. 在展示关加入有光和无光的对照样本，包含墙角、门、掩体、白红绿蓝黑实体和密集弹幕。在测试配置或展示页提供总开关和环境亮度预设，用同一场景做对照。
2. 将光源随实体出生、换色、弹反、死亡和回收同步。切房、重开和阵亡重新分配灯位，验证暂停时位置和状态稳定。
3. 在教学房、三色混战、三个双色 Boss 及最终 Boss 的多轮弹幕中检查地板、障碍物、锁门和预警对比。测试全屏和缩小窗口，确保画面缩放与地图逻辑坐标一致。以点光关闭为基线，在同场景记录可见弹数、活跃灯数与帧耗时，再定点光预算，起点可选 1 个固定玩家灯、1 个 Boss 或精英灯、3 个近敌灯与 2 个近弹灯。
4. 检查武器与强化像素图标、HUD 文本、奖励弹窗和外部显示菜单保持既有颜色与清晰度。
