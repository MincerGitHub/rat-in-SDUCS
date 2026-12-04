# CatGame

Godot 4.7 项目，使用 Compatibility 渲染器。

## 启动

在 Godot 中导入本目录的 `project.godot`，点击运行项目或按 F5。
主场景为 `scenes/floor.tscn`。

## 操作

- WASD：移动；Shift：跑步；Space：跳跃。
- 鼠标：转向；滚轮：调整镜头距离；Esc：释放鼠标。
- E：开关附近的门；V：切换第三人称/总览。
- Tab：俯视图；R：显示/隐藏屋顶；F：重置。

中央门厅一侧设有警察检查点，包含手势、追踪行为和阻止通行的碰撞墙。

## 检查

`godot --path . --script check_police_checkpoint.gd`

检查警察追踪、冲刺跟随、手部生成、双向碰撞、跳跃阻挡及快速跨越保护，需要图形环境。

## 第三方资源

警察模型来自 Vocations and Uniforms Forge 资源包；随附许可见 `assets/police/LICENSE.txt`。
运行时手部重建和行为动画位于 `scripts/police_detailed_hands.gd` 和 `scripts/police_blocker.gd`。