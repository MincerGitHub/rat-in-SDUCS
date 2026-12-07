# 助教角色与难度

助教使用 **Kenney Mini Characters 2.0 的 character-male-e**：棕色短发、大头短腿、圆眼镜、白色上衣、黄色背带与深色鞋子。额外的小工牌附在躯干骨骼上，会跟随动画移动。角色约 1.72 米高，横向比原始等比模型收窄约 12%（缩放为 2.24 / 2.55 / 2.55），视觉朝向转换为 -Z，匹配 AI 的面朝方向。

- `assets/models/teaching_assistant/kenney/character-male-e.glb`：官方人物网格、7 根骨骼与 32 个动画，约 230 KB。
- `assets/models/teaching_assistant/kenney/Textures/colormap.png`：GLB 引用的原始配色贴图，需与模型一同保留。
- `assets/models/teaching_assistant/kenney/License.txt`：Kenney 原始 CC0 授权说明。
- `assets/models/teaching_assistant/LICENSE.md`：来源与项目内改动说明。
- `scenes/characters/teacher_visual.tscn`：独立视觉场景，保存模型缩放与朝向。
- `scripts/ai/teacher_visual.gd`：选择 idle、walk、sprint，带过渡混合；暂停 AI 时暂停动画，恢复后继续播放。小工牌由 BoneAttachment3D 绑定到 torso。
- `teacher.tscn` 与 `scripts/ai/teacher.gd`：角色碰撞、视线、导航和抓捕逻辑。

## 抓捕表现

抓住猫后，停止院楼活动并锁住输入，镜头切到助教和猫的侧前方。助教播放 pick-up 伸手动作，接着切到 holding-both，把猫抱到双手前停留片刻，再转入笼中答题。整段约 1.08 秒；答题倒计时在进笼之后才开始。

抓捕期间不能重复抓捕、完成目标或通过传送门返回；已完成的任务和猫原先的位置会保留。答题逃脱后继续原有嘲讽、恢复位置和 5 秒保护流程。

模型来源：https://kenney.nl/assets/mini-characters

| 参数 | 原值 | 当前值 |
| --- | --- | --- |
| 巡逻速度 | 1.2 米/秒 | 1.8 米/秒 |
| 调查/搜索速度 | 1.0 米/秒 | 2.5 米/秒 |
| 追逐速度 | 2.2 米/秒 | 4.0 米/秒 |
| 路径重算间隔 | 0.5 秒 | 0.25 秒 |

猫正常移动为 3.5 米/秒，因此助教可以在直线追逐中缩短距离。视距、墙体遮挡、丢失目标后的搜索和脱笼 5 秒保护继续生效；玩家需要利用视线遮挡、柜子和绕行来摆脱追逐。

路径移动会消耗已到达的中间点，并限制最后一段位移，避免速度提升后在同一路径点附近反复移动。

助教可主动打开路线上的木门。门开始转动、转动期间和结束都会刷新门口附近导航；关门会让当前路径失效，追逐时助教可重新开门继续进入教室。具体规则与检查见 `docs/assistant-doors.md`。

巡逻现使用 `scenes/levels/teacher_patrol_route.tscn` 的 15 个可编辑点，覆盖约 70 米长的走廊、西端电线、实验室入口及中央大厅铃铛区域。点位会检查网格可达性；脚步与完整巡逻检查见 `docs/paw-patrol.md`。

`tests/teacher_behavior_integration.gd` 验证正常奔跑时距离缩短、实际速度、骨骼冲刺动画、躲藏脱离追逐和暴露后抓捕。已有总检查会调用它：

```powershell
Godot --headless --path . --script res://tests/college_integration.gd --quit-after 3000
```
