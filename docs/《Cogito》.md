# Cogito 系统调研与《山青行动》应用分析

## 1. 调研范围与结论

调研对象是本机 `E:/Godot/cogito`。以下路径除特别说明外都相对于该项目的 `res://addons/cogito/`。文件树列出系统的主要入口、数据和示例，不表示复制这些文件即可独立运行。`res://` 指 Godot 项目根目录；`.tscn` 是场景，`.tres`/`.res` 是 Resource，`.gd` 是 GDScript，`.glb`/`.gltf` 是 3D 模型，`.png` 是图片，`.ogg`/`.wav` 是音频，`.gdshader` 是 Shader。

依据是本地 `project.godot`、README、场景与脚本。Godot AI 的 Model Context Protocol（MCP）连接到 Cogito 的 Godot 4.7.2 编辑器，启动了主菜单和 `COGITO_3_Lobby.tscn`，读取了运行时场景树。Lobby 中可以看到 advanced player、任务区域、门、开关和可拾取道具。运行场景及读取节点只证明这些节点已加载；没有逐项完成交互、NPC 巡逻或存读档的运行验证。README 标注 Cogito 1.2.0，`plugin.cfg` 标注 1.2.0-rc；以当前本地文件为准。

《山青行动》的关键循环是：猫探索 → 执行三个目标 → 声音吸引教师 → 教师调查或追捕 → 全目标完成后到出口，或者被抓失败。最有价值的是 Cogito 的交互、噪声、NPC 感知与导航机制；猫的尺寸、动作和视角、任务具体规则、躲藏、痕迹、抓捕及胜负流程仍需要本项目实现。策划中的“全部目标完成”和“完成后前往出口”存在表述差异，本文按核心玩法中较具体的“全部完成后前往出口”设计，最终规则由策划决定。

## 2. 总体组织

```text
cogito/
├── project.godot                   # 主场景、InputMap、Autoload、碰撞层、渲染设置
├── default_bus_layout.tres         # 音频总线
└── addons/
    ├── cogito/                     # 游戏框架、示例场景、示例素材
    │   ├── CogitoObjects/          # 玩家、门、开关等对象脚本
    │   ├── Components/             # 交互、属性、提示等组件
    │   ├── CogitoNPC/              # NPC 场景、感知、巡逻、状态处理
    │   ├── InventoryPD/            # 物品、背包数据和界面
    │   ├── QuestSystem/            # 任务资源、管理器和更新组件
    │   ├── SceneManagement/        # 场景切换、存档与恢复
    │   ├── DynamicFootstepSystem/   # 材质脚步、脚步噪声
    │   ├── EasyMenus/               # 主菜单、设置、暂停、存档界面
    │   ├── Wieldables/             # 手持物与动画
    │   ├── FloatableBody/           # 流体区域与浮力
    │   ├── PackedScenes/           # 玩家和交互物的可实例化场景
    │   ├── DemoScenes/             # 大厅、实验室和示例道具
    │   ├── Assets/                 # 模型、贴图、音频、动画、特效
    │   ├── Localization/ Theme/    # 翻译、字体与界面主题
    │   └── Scripts/                # 公共控制器、HUD、区域等
    ├── godot_state_charts/         # 状态图插件，NPC 和 advanced player 使用
    ├── input_helper/               # 输入设备检测和按键配置
    ├── quick_audio/                # 音效播放辅助
    └── godot_ai/                   # 编辑器与 MCP 的开发工具
```

场景把脚本、子场景、模型、音效和 Resource 连接起来。常见链路是：**关卡实例化对象场景 → 对象绑定脚本及交互组件 → 玩家探测组件找到对象 → 对象处理交互 → 信号驱动任务、声音或界面**。类通过 Godot `class_name`、节点路径、signals、组和 Autoload 联系，不能只按文件夹判断依赖。

`project.godot` 注册 `Audio`、`InputHelper`、`DebugLine`、`CogitoGlobals`、`CogitoGameConfig`、`CogitoSceneManager`、`CogitoQuestManager`、`MenuTemplateManager`、`InputRouter` 等 Autoload；动作有 `forward/back/left/right`、`jump`、`crouch`、`sprint`、`interact/interact2`、inventory、quickslot 等。物理层 1–6 分别命名为 Environment、Interactables、Water、NonPhysicalInteractables、Player、NPC；噪声默认还使用第 10 层（值 512）。这些全局设置是迁移依赖的一部分。`CogitoSettings.tres` 和 `cogito_settings.gd` 提供默认场景、菜单、音效等配置。

## 3. 玩家、视角与移动

```text
PackedScenes/cogito_player_simple.tscn
PackedScenes/cogito_player_advanced.tscn
CogitoObjects/cogito_player.gd
CogitoObjects/cogito_player_simple.gd
CogitoObjects/cogito_player_advanced.gd
Components/PlayerInteractionComponent.tscn + .gd
Components/interaction_raycast.tscn
Scripts/interaction_raycast.gd, player_animation_tree.gd
Assets/Animations/player_eyes.tres
addons/godot_state_charts/
```

`CogitoPlayer` 继承 `CharacterBody3D`，simple 与 advanced 各自继承它。simple 的运动逻辑集中在脚本；advanced 场景配置 `StateChart` 和状态处理，用于更复杂的动作。脚本公开行走、冲刺、蹲下、跳跃、头部摇晃、楼梯和梯子等参数；advanced 还包含边缘攀爬、游泳等处理。移动使用物理速度与 `move_and_slide()`，鼠标和手柄控制相机。玩家场景包含站立和蹲下碰撞体、头部/相机层级、交互射线、脚步、属性、HUD 和背包。advanced 还带 StateChart、AnimationTree、骨架等。

**具体资产与节点**：`CharacterBody3D`、`CollisionShape3D`（站立/蹲下）、`Camera3D`、`RayCast3D`/`ShapeCast3D`、`AnimationPlayer`/`AnimationTree`、移动音效 `AudioStream`、脚步 `AudioStreamRandomizer`；有可见身体时需带 Skeleton 的模型和相应动画。simple 玩家引用 `player_eyes.tres`、`generic_footstep_profile.tres`、`Player_HUD.tscn`、背包资源及交互子场景。上述示例玩家围绕人类第一人称和手持物组织，不能只缩放模型就得到猫的运动体验。

**本游戏**：策划未指定第一或第三人称；先以目标视角为前提验证猫高度、碰撞体、镜头、跳跃距离和桌下空间。可参考 simple 的 `CharacterBody3D` 运动、交互射线与楼梯处理。若保留 Cogito NPC 原代码，猫需满足其 `CogitoPlayer` 类型及 `head`、`visibility_attribute`、`is_dead` 等实际引用；若自写猫控制器，则需修改 NPC 的类型判断和引用。猫的攀上桌面、钻柜、潜行及镜头遮挡需要额外设计。

## 4. 交互与场景物体

```text
Scripts/interaction_raycast.gd
Components/interaction_raycast.tscn
Components/PlayerInteractionComponent.gd + .tscn
Components/Interactions/
├── InteractionComponent.gd       # 基类、输入动作、提示、属性条件
├── BasicInteraction.gd + .tscn   # 调用父对象 interact()
├── HoldInteraction.gd + .tscn    # 按住与进度界面
├── PickupComponent.gd + .tscn    # 收入 Inventory
├── CarryableComponent.gd + .tscn # 物理搬运、丢放、投掷
├── CustomInteraction.gd, DualInteraction.gd, ExtendedPickupInteraction.gd
├── LockInteraction.gd, lockpick_interaction.gd
└── ReadableComponent.gd, SpinnerInteraction.gd, BackpackComponent.gd
CogitoObjects/cogito_object.gd, cogito_door.gd, cogito_switch.gd, cogito_button.gd
PackedScenes/door.tscn, document.tscn, carriable_box.tscn, keypad_prefab.tscn
DemoScenes/DemoPrefabs/generic_switch.tscn, laptop.tscn
```

相机的 `InteractionRayCast` 每帧优先读取射线命中；无有效目标时从 `ShapeCast3D` 选择靠近热点的 `interactable` 组对象，并发出 seen/unseen。`PlayerInteractionComponent` 保存目标，向 HUD 发交互组件列表；对应 InputMap 动作发生时，找到匹配的 `InteractionComponent` 并调用 `interact()`。`CogitoObject` 启动时加入 `interactable`，查找其子孙交互组件；组件可提供提示文字、输入动作、禁用状态和属性检查。物体的碰撞体必须让射线命中到正确对象，碰撞层也要匹配；只有视觉模型不会自动变成交互物。

`BasicInteraction` 可调用父对象的 `interact()` 并发出交互信号；门脚本负责旋转、滑动或动画式开关，支持锁和音效。`CarryableComponent` 面向 `RigidBody3D`，以速度拉向相机前的位置，投掷时施加冲量。`PickupComponent` 则把 `InventorySlotPD` 写入玩家背包，成功后释放世界物体，两者语义不同。Hold 通过 HUD 进度组件处理持续交互。示例 `laptop.tscn` 同时有可搬运、拾取及两个任务更新节点，拾取信号连接任务更新器；`computer_mouse.tscn` 只是 `StaticBody3D` + Mesh + CollisionShape，并非现成偷鼠标目标。

**具体资产**：目标的 `.glb`/`.gltf` 模型和材质贴图；可命中的 `CollisionShape3D`；固定物可用 `StaticBody3D` 或带运动的 `AnimatableBody3D`，物理搬运用 `RigidBody3D`；提示文字/可选 `Texture2D`、交互或碰撞 `AudioStream`、必要时 `AnimationPlayer`。现有 `scenes/objects/配电箱.tscn` 仅包含模型实例，没有交互组件和碰撞体；`classroom.tscn` 引用了桌、椅和配电箱，但这些模型引用本身不提供目标逻辑。

**本游戏**：电线可用可命中碰撞体 + 按住进度 + 啃断后的模型/动画 + 完成信号；鼠标可用拾取或嘴部携带，按“拿起即完成”还是“带至指定处”决定；铃声可用按钮交互 + 音效 + 噪声事件。目标成功信号连接关卡目标管理器，避免只播放音效却没有改变任务状态。

## 5. 噪声、脚步和教师听觉

```text
Scripts/object_noise.gd
DynamicFootstepSystem/Scripts/footstep_surface_detector.gd
DynamicFootstepSystem/Scripts/footstep_surface.gd
DynamicFootstepSystem/Scripts/footstep_material_library.gd
DynamicFootstepSystem/Scripts/footstep_material_profile.gd
DynamicFootstepSystem/FootstepProfiles/{generic,dirt,grass,stone,wood}_footstep_profile.tres
DynamicFootstepSystem/FootstepMaterialLibrary/sample_footstep_material_library.tres
DynamicFootstepSystem/Assets/Audio/{Dirt,Grass,Stone,Wood}/*.ogg
CogitoNPC/detection/hearing_detection.gd
CogitoNPC/npc_states/npc_state_alerted.gd, npc_investigate.gd
```

`FootstepSurfaceDetector` 向下发射射线，通过地面 `FootstepSurface` 或材质库选择脚步音频；找不到时使用 fallback。材质库将 Material 映射到音频配置及声音倍率。材质分支或 fallback 分支调用 `_spawn_footstep_noise()`，以移动速度除以 `sound_reduction_divisor` 创建 `ObjectNoise`；NPC 脚步通过 `is_npc` 排除。**源码细节：直接命中 `FootstepSurface` 的分支播放后立即返回，没有调用 `_spawn_footstep_noise()`；地面射线没有命中也不会产生脚步噪声。** 因此使用该分支时要补充噪声生成，不能假设所有脚步都会吸引教师。

`ObjectNoise` 是临时 `Area3D`，有球形碰撞体、`magnitude`（球半径）、持续时间和 `Footstep`/`Impact` 类型，时间结束后释放。教师的听觉 Area 与其相交时：Impact 记录声音位置并发送 `alerted`；大于忽略阈值的 Footstep 按 Curve 累积怀疑，超过阈值发送 `investigate`。`Alerted` 等待、前往声音位置、停留后返回巡逻；`Investigating` 设置导航目标，听觉与视觉怀疑都归零时尝试返回巡逻。听觉源码声明 `suspicion_decay_rate`，但当前 `_process` 使用 `current_suspicion -= delta`，调该字段本身不能改变实际衰减速度。

**音频播放和游戏感知是两条链路**：播放 `AudioStreamPlayer3D` 并不会自动生成 `ObjectNoise`；仅创建噪声区域也不保证玩家能听到对应声音。`CogitoObject` 只有在 `was_thrown`、有 RigidBody 且配置 `noise_magnitude_when_impacting > 0` 时，在碰撞回调生成 Impact；任意对象的普通碰撞或开关响声不会自动触发教师听觉。

**具体资产**：猫爪不同表面的 `.ogg`/`.wav` 音频、落地音频、铃声和咬线音频；`AudioStreamRandomizer` 音频集合；可选的 Material→脚步 Profile `.tres`；碰撞地面和正确的噪声/听觉 mask。玩法信号还需世界坐标、半径、类型、持续时间。需要检查听觉 `Area3D` 的 mask 对应噪声层。

**本游戏**：将猫脚步按走/潜行/落地产生不同强度；铃声主动创建 Impact 型噪声，音效播放与噪声生成由同一次交互共同触发。啃线可产生周期性脚步型怀疑或一次 Impact，具体取决于策划。Cogito 听觉以球形区域相交实现，源码没有对声音穿墙做遮挡衰减；若需要隔墙效果需另加规则。

## 6. 教师 NPC：导航、感知和行为

NPC（Non-Player Character，非玩家角色）的示例场景将人物、导航、感知和状态图放在一起：

```text
CogitoNPC/
├── cogito_npc.tscn + cogito_npc.gd
├── cogito_patrol_path.gd, cogito_patrol_point.gd
├── npc_state_processor.gd, cogito_npc_posture.gd
├── detection/{sight_detection,hearing_detection,detection_indicator}.gd
├── detection/basic_{sight,hearing}_indicator.tscn
├── npc_states/npc_state_patrol_on_path.gd
├── npc_states/npc_investigate.gd, npc_state_alerted.gd
├── npc_states/npc_state_chase.gd, npc_state_searching.gd, npc_state_attack.gd
├── cogito_npc_animation_blend_tree.tres, mannequin_ragdoll.tscn
└── npc_states/npc_state_machine.gd   # 同目录还有旧式状态机；实际示例以场景中的 StateChart 为准
Assets/UniversalAnimationLibrary/AnimationLibrary_Godot_Standard.glb
addons/godot_state_charts/
```

`cogito_npc.tscn` 的根是 `CharacterBody3D`，包含 `NavigationAgent3D`、StateChart、骨架和 `AnimationTree`、视野区域、听觉区域、脚步和生命组件。行为状态包括 Idle、Patrolling、Investigating、Alerted、Chasing、Attacking、Searching；动作姿态还有上半身和下半身状态。每个状态的 `StateProcessor` 接收进入、退出及物理帧回调；设置当前行为，调用 NPC 移动函数或发送状态事件。`CogitoPatrolPath` 引用起点，`CogitoPatrolPoint` 引用后续点；NavigationAgent 根据目标位置取得下一路径点，角色负责速度与 `move_and_slide()`。关卡还须提供可用 NavigationRegion3D/NavigationMesh、碰撞几何和通行空间，单独放 NPC 与巡逻点不足以导航。

视觉先用锥形 `Area3D` 收集玩家，再从 NPC 头部向玩家 `head` 发射射线判断遮挡；距离、玩家 visibility 属性、delta 时间影响怀疑积累。达到调查阈值生成目标点，达到敌对阈值且处于调查状态时追逐玩家。`response_to_player` 需要适当配置；默认 Neutral 不会按 hostile 玩家追捕处理。追逐更新导航目标并检查视线，失去视线一段时间进入搜索；搜索经过失去视线点和最后可达点，重新发现则追逐，结束后回巡逻。

**具体资产**：教师模型 `.glb`（若用现有 AnimationTree，需兼容骨架、骨骼名称及动画轨道）、站立/行走/奔跑/调查与抓捕动画、脚步和提示音；`CharacterBody3D` 与碰撞形状、NavigationAgent、头部位置/视锥、听觉球、巡逻 Marker 和 NavigationMesh。示例包含 `LookAtModifier3D`、头部骨骼挂点及手部附件，换模型要重新设置节点引用和动画，不能直接替换 Mesh 后假定可用。

**本游戏**：可以参考或改造巡逻→听声警觉→调查→发现猫→追逐→搜索→巡逻。追到近距离后原示例默认转入攻击，不等于抓捕失败，需改为发送 `caught` 给关卡管理器。桌下通过真实碰撞遮挡视线；柜内可增加隐藏状态或遮挡几何，并明确猫能否被听到。策划提到“发现痕迹”，当前已核对的 sight 入口只加入 `CogitoPlayer`，没有通用的目标痕迹检测，需要新增可检测痕迹及调查目标逻辑。导航范围按教师的身体宽高烘焙；猫能经过的桌下未必能让教师进入。

## 7. 属性、光照与生命

```text
Components/Attributes/cogito_attribute.gd
Components/Attributes/cogito_{health,stamina,visibility,light_meter,sanity,oxygen}_attribute.gd
Components/Attributes/{Health,Stamina,Visibility,LightMeter,Sanity,Oxygen}Attribute.tscn
Components/LightzoneComponent.gd + .tscn
Components/HitboxComponent.gd + .tscn
Components/UI/UI_Attribute*.tscn + .gd
Scripts/cogito_attribute_zone.gd, hazard_zone.gd
```

属性组件记录名称、当前值及上下限，并发出数值变化信号；玩家启动时收集属性，HUD 组件订阅显示，其他组件可按名称查询。生命、耐力等有各自逻辑；Visibility 与 NPC 视线积累相关。`LightzoneComponent` 是配置的区域信息，配合 light meter 等逻辑，并不意味着自动分析所有实际光照。Hitbox 和区域能对属性施加影响。

**具体资产**：属性节点场景和数值配置、可选属性图标 `Texture2D`、条形或圆形 HUD 场景、伤害/反馈音效，光照区域需 `Area3D` 与 `CollisionShape3D`。对本游戏，潜行初期可直接由真实遮挡和移动声音决定，若要黑暗影响发现速度再接 Visibility；抓住即失败不必先引入生命和伤害体系。

## 8. 物品、背包、容器和手持物

```text
InventoryPD/cogito_inventory.gd, cogito_pickup.gd, CogitoQuickSlots.gd
InventoryPD/CustomResources/InventoryItemPD.gd, InventorySlotPD.gd
InventoryPD/CustomResources/{KeyItemPD,ConsumableItemPD,AmmoItemPD,WieldableItemPD,CombinableItemPD,CurrencyItemPD}.gd
InventoryPD/Inventories/PlayerInventory_FIXED.tres
InventoryPD/Items/Cogito_Laptop.tres, Cogito_Flashlight.tres, Cogito_Key.tres, ...
InventoryPD/UiScenes/InventoryUI.tscn + .gd, Slot.tscn + .gd, inventory_interface.gd
CogitoObjects/cogito_container.gd, cogito_lootable_container.gd, cogito_vendor.gd
Components/LootComponent.gd, Components/LootTables/*.gd + *.tres
Scripts/cogito_wieldable.gd
Wieldables/{flashlight,toy_pistol,pickaxe,laser_rifle}.tscn + wieldable_*.gd
Wieldables/Animations/*.res
PackedScenes/Pickups/*.tscn, container.tscn, loot_chest.tscn
```

`InventoryItemPD` 是定义资源：名称、描述、图标、是否堆叠、尺寸、丢弃场景、拾取/使用音效等；`InventorySlotPD` 记录物品、数量和起始格。`CogitoInventory` 是存储、放置、合并、移动、使用的 Resource，通过 `inventory_updated` 通知 `InventoryUI` 重建网格。拾取世界场景中的 `PickupComponent` 持有 Slot，成功加入后移除世界对象；物品的 `drop_scene` 可在丢弃时重新实例化。容器拥有另一份 inventory；界面可同时展示玩家和容器。QuickSlots 引用背包 Slot；手持物 Item 对应一个单独的场景，装备时由 `PlayerInteractionComponent` 实例化到手持容器。

**具体资产**：每种物品的 `.tres` 定义、图标 PNG、世界中模型与碰撞体的 `.tscn`、拾取/丢弃音效；若可手持还需第一人称模型、动画 `.res`、动作脚本与可选弹药数据。示例 `Cogito_Laptop.tres` 指向图标、拾取音效和 `laptop.tscn`；后者反过来通过 Slot 引用物品定义，并连接任务更新。场景文件和数据资源各有职责。

**本游戏**：仅偷一个鼠标时，可直接记录“携带鼠标”并把模型挂到猫嘴/附近挂点；如果需要多物品、交换或丢弃，再采用 Inventory 的 Item/Slot 思路。完整网格背包、武器、弹药、货币和商店目前与策划无直接关系。

## 9. 任务、世界状态与胜负

```text
QuestSystem/cogito_quest_manager.gd
QuestSystem/CustomResources/cogito_quest.gd, cogito_quest_group.gd
QuestSystem/QuestGroups/{available,active,completed,failed}_quests_group.gd
QuestSystem/Components/cogito_quest_updater.gd, ui_quest_hud.gd, QuestEntry.tscn
QuestSystem/Quests/DemoSceneQuests/{Demo_StealLaptop,Demo_DeliverLaptop,Demo_AccessArchive}.tres
Scripts/cogito_world_state.gd, SceneManagement/world_property_setter.gd
DemoScenes/DemoWorldState.tres
```

`CogitoQuest` Resource 保存任务名、文本、计数和完成/失败状态；Autoload `CogitoQuestManager` 维护 available、active、completed、failed 四组，发出任务开始、更新、完成、失败信号。`CogitoQuestUpdater` 可由玩家进入区域或物品拾取信号调用，执行开始、完成、失败或增减计数。大厅中的笔记本拾取与两个 updater 连接，是任务与交互组合的具体例子。`CogitoWorldState` 为键值字典，适合如电源开关一类跨对象状态。

**具体资产**：每个目标的 `CogitoQuest` `.tres`、文字、可选开始/完成/失败音效、任务列表 UI；事件源场景与 updater 信号连接。源码 `change_quest_counter()` 使用 `== goal`，越过目标值不会经此分支自动完成；`CogitoQuest.update()` 当前仅标记完成。模板提供基本任务状态，而没有本游戏的“全部完成后到出口”和“被抓失败”完整关卡规则。

**本游戏**：为咬线、偷鼠标、触铃定义三个独立完成标记；目标完成事件更新 UI。另设 LevelManager 汇总三项，只有完成后出口 Area 才允许胜利；教师抓捕事件直接失败，重开重置场景及目标。电源状态可驱动对应灯或设备，但单纯修改字典不会自动生成所需视觉与交互效果。

## 10. 场景切换与存档

```text
SceneManagement/cogito_scene_manager.gd
SceneManagement/cogito_scene.gd, cogito_scene_state.gd
SceneManagement/cogito_player_state.gd
SceneManagement/cogito_player_{simple,advanced}_state.gd
SceneManagement/loading_screen.gd, LoadingScene.tscn
Scripts/scene_transition_zone.gd, cogito_world_state.gd
EasyMenus/Scenes/SaveLoadMenu.tscn
```

`CogitoSceneManager` 是 Autoload：维护当前玩家、关卡、世界字典和活动槽位。玩家状态 Resource 保存位置、属性、背包、任务等；场景状态保存对象数据。`Persist` 组中有 `save()` 且是已实例化场景的对象，会保存文件路径、父节点、位置等，并在加载时重新实例化；`save_object_state` 组则按节点路径恢复已有对象状态。场景切换区域先保存临时状态，再调用 loading scene；目标关卡的 connector 决定玩家出现位置。槽位文件在 `user://saves/`，这是 Godot 用户数据目录而非项目目录。

**具体资产**：可实例化的对象 `.tscn`、各对象 `save()`/`set_state()`、玩家状态 Resource、关卡 connector `Node3D`、加载界面和存档槽 UI；可选缩略图。重开一层关卡可以先重载场景，跨关卡存档需逐项确认目标、动态对象、教师状态及 Resource 是否正确恢复。

## 11. 菜单、输入、HUD 与本地化

```text
EasyMenus/Scenes/{main_menu,PauseMenu,OptionsTabMenu,SaveLoadMenu}.tscn
EasyMenus/Scripts/{main_menu_controller,pause_menu_controller,OptionsTabMenu,input_map_updater}.gd
Scripts/cogito_game_config.gd, input_router.gd, player_hud_manager.gd
PackedScenes/Player_HUD.tscn, death_screen.tscn
Components/UI/UI_{Prompt,Hint,ObjectName,AttributeDisplay}Component.tscn
Theme/Cogito_Theme_A.tres
Localization/po_files/cogito_{en,de}.po
Localization/scripts/{language_select,loc_resource_parser}.gd
addons/input_helper/, addons/quick_audio/
```

InputMap 将物理键和手柄映射到动作；InputHelper 检测设备、配合菜单重新绑定；InputRouter 管理不同界面的输入。HUD 接收交互提示、属性和任务等信号。设置菜单通过 `CogitoGameConfig` 修改显示、音量和输入配置；本地化资源提供英文、德文，`loc_resource_parser.gd` 提取部分 Resource 中的文本。

**具体资产**：Control 场景、Theme `.tres`、字体 `.ttf`、提示图标 PNG/SVG、按钮音效、翻译 `.po`、输入图标图集。中文需要自己的中文字体和翻译文本。可以借鉴暂停、重新开始和目标提示；当前项目还没有这些界面或输入映射。

## 12. 环境物理和其他系统

| 系统 | 主要文件及机制 | 具体资产 | 本游戏用途 |
|---|---|---|---|
| 属性反应 | `Components/Properties/cogito_properties.gd`；物体接触、计时后处理可燃、潮湿、导电及火焰，发出状态信号 | `CogitoProperties.tscn`、碰撞回调、火/水/电特效 `.tscn`、音效 | README 将其列为开发中；咬断配电箱可先直接切电及生成火花，复杂传播以后再考虑 |
| 流体和游泳 | `FloatableBody/*.gd`、`Scripts/water_area.gd`、advanced player 的游泳逻辑 | 流体 `Area3D`、碰撞体、水 Shader、音效、浮动物体 | 策划暂无水域目标 |
| 灯、开关、压力板 | `cogito_switch.gd`、`cogito_button.gd`、`cogito_pressure_plate.gd`，可调用其他对象或发送信号 | 按钮/灯模型、碰撞体、动画、开关音效、灯光节点 | 适合铃、配电箱和机关；需要增加明确的目标和噪声事件 |
| 门和锁 | `cogito_door.gd`、`LockInteraction.gd`、`lockpick_interaction.gd`、`CogitoLockpickMinigame.tscn` | 可动门 Mesh、碰撞、转轴或动画、钥匙 Resource、UI、声音 | 教室门和柜门可参考；开锁小游戏暂非核心 |
| 武器、投射物、伤害 | `Scripts/cogito_wieldable.gd`、`Wieldables/`、`cogito_projectile.gd`、`HitboxComponent.gd` | 手持模型、动画、弹丸场景、碰撞、音效、特效 | 策划暂不做复杂战斗 |
| 场景效果和事件 | `Scripts/cogito_cutscene_trigger.gd`、`particle_controller.gd`，`Assets/VFX/` | Camera3D、AnimationPlayer、粒子、材质、贴图、音频 | 火花、灰尘、目标反馈可选用对应思路 |
| 对话插件接口 | `Components/Interactions/Addons/{DialogicInteraction,DialogueManagerInteraction}.gd` | 对话插件、对话数据、界面 | 只是接口；不能据此认定当前项目已包含完整对话插件或剧情 |
| 坐下与载具 | `CogitoObjects/cogito_sittable.gd`, `cogito_vehicle.gd`，示例场景 | 座位、进入/离开 Marker、碰撞与可选动画 | 藏进柜子可借鉴定位点，但坐下逻辑不能直接等同隐藏和教师感知规则 |

## 13. 应用于《山青行动》的具体方案

### 13.1 现状与依赖选择

目前 `E:/Godot/rat-in-sducs/project.godot` 使用 Godot 4.7 Forward Plus，只启用 Godot AI，未设置主场景；`scripts/` 没有游戏脚本。教室是 CSG 几何加桌、椅、配电箱模型实例。模型在场景里被放大约 9–10 倍，教室地面与墙体也有较大缩放；需要先统一世界尺寸，再据此设置猫、教师、交互距离、噪声半径与 NavigationMesh。当前尚未核对这些模型的真实尺寸及完整碰撞，不能把场景视为已经可导航的关卡。

优先借鉴的顺序：猫移动与互动 → 三种目标和目标管理 → 教师导航与感知 → 噪声 → 躲藏、抓捕、出口 → 界面和音效。可先在隔离副本中尝试 Cogito 示例，选择整体引入依赖或按机制改写；跨插件直接复制少数脚本会遇到 `CogitoPlayer`、Autoload、其他 `class_name`、InputMap、碰撞层、场景子节点和资源路径依赖。当前文档是设计分析，尚未迁移代码。

### 13.2 建议场景组织

```text
scenes/levels/classroom.tscn
├── LevelGeometry                  # 院楼模型、桌椅、碰撞、导航区域
├── Cat                          # CharacterBody3D、相机、交互检测、碰撞
├── Teacher                      # CharacterBody3D、NavigationAgent、视听检测、状态
├── PatrolPoints                 # 可达的巡逻点
├── Objectives
│   ├── CableObjective           # 碰撞 + 按住交互 + 完成后的表现
│   ├── MouseObjective           # 拾取/携带 + 目标事件
│   └── BellObjective            # 交互 + 音效 + 噪声事件
├── HidingPlaces                 # 柜子/桌下的碰撞或隐藏区域
├── Exit                         # Area3D 与碰撞体
├── LevelManager                 # 三个目标、胜负与重新开始
└── HUD                          # 当前目标、互动提示、胜负画面
```

建议保留现有 `assets/models` 作为视觉资源，新增可交互 `.tscn` 包装它们：根节点承载物理体与脚本，子节点承载模型、碰撞体、交互组件和音频。信号的连接关系为：目标交互成功 → 目标完成信号 → LevelManager 更新目标；同一次行为 → AudioStreamPlayer3D 播放声音 + 噪声 Area → 教师 Hearing → 状态图；教师抓到猫 → LevelManager 失败；出口进入 + 全目标完成 → 胜利。

### 13.3 逐项目标

1. **啃断电线**：电线模型与碰撞；可选完整/断开两种外观、啃咬动画与音效、火花粒子。猫持续交互达到时间后改变电线状态，发出一次完成信号；声音按设定频率生成可被教师检测的噪声。配电箱是否能打开及切电后影响哪些灯，需要单独连接对象。
2. **偷鼠标**：鼠标模型与碰撞，拾取后隐藏地面模型并在猫的嘴部 Marker 显示携带模型；如果目标要求带走，则进入指定区域才完成。若只要求拾取则拾取时完成。放下时恢复物理物体与状态；是否允许通过柜门需按猫和物体尺寸设计。
3. **触发铃声**：铃或开关模型、碰撞、播放铃声的 AudioStreamPlayer3D；交互时同时产生 Impact 噪声并完成目标。教师是否会重复调查由关卡规则明确；不能只依赖播放音效。

### 13.4 资产清单

| 用途 | 本游戏需要的具体资产 | 用途和连接 |
|---|---|---|
| 院楼 | 一层楼 `.glb` 或分区场景、墙地材质和贴图、简化碰撞 | `LevelGeometry`；为教师生成 NavigationMesh |
| 猫 | 猫模型 `.glb`、材质贴图；按实际视角需要 idle/walk/run/jump/潜行/啃咬/携带动画；脚步与叫声音频 | `Cat`；骨架与 AnimationTree、交互和声音关联 |
| 教师 | 人物 `.glb`、骨架、idle/walk/run/调查/抓捕动画及脚步音效 | `Teacher`；重新映射动画、头部与碰撞 |
| 目标 | 电线及断线状态、鼠标、铃/开关模型；各自碰撞；啃咬、拾取、铃声、火花素材 | 分别封装为目标场景并发送完成及声音事件 |
| 躲藏 | 桌柜模型、柜门可动部分、碰撞、隐藏检测区域或遮挡几何 | 决定视线是否受阻、猫是否处于隐藏状态 |
| 界面 | 中文字体、交互提示、目标列表、胜负和重开界面、可选发现提示图标 | 订阅交互、目标和关卡状态信号 |
| 音频 | 猫爪在地砖/木地板上的脚步、落地、咬线、铃、物体碰撞、教师脚步 | 音频播放和 AI 噪声事件分别配置 |

### 13.5 建议验证顺序

先在一个教室和走廊中验证：猫在正确尺寸下移动与躲桌、目标能被选中且完成一次、铃声播放并使教师走向声音、教师被墙遮挡时失去视线且能搜索回巡逻、靠近抓捕时失败、三个目标完成后出口胜利。每一项分别检查可见表现与状态变化，再扩展整层楼。具体数值需在统一尺度后调节。

## 14. 素材许可与引用

Cogito 根目录 `LICENSE` 为模板代码的 MIT 许可；`cogito_credit_list.txt` 列出 Cogito 团队和 Kenney、Quaternius 等素材作者。第三方模型、音效、字体和插件不应仅凭根目录 LICENSE 推断均采用同一许可。实际复制前应逐项查看素材随附许可和作者要求，记录来源及所需署名。本文提供的路径用于定位本地文件，不代表已经将任何资源导入本游戏。
