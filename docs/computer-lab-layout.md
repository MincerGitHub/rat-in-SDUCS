# 西侧机房桌椅

参照机房照片，在主关卡西侧实验室（x 约 -31.2 至 -14.8，z 约 5.5 至 16.8）布置 48 套实验室桌与黑色椅子：4 排，每排左右各 6 套，同向朝向门口一侧。东墙另有 3 把备用黑椅，保留两扇门、灭火设施与传送门。

场景入口为 LevelGeometry/实验室/ComputerLabFurniture。scenes/levels/computer_lab_furniture.tscn 保存布局，computer_workstation.tscn 保存单套桌椅。桌子按 1.45 倍统一缩放；两组机位之间约 1.5 米，排距 2.25 米。

## 性能优化

原始模型保留在 assets/models/实验室桌 与 assets/models/黑色椅子。机房实际使用 assets/models/computer_lab 下的减面副本，保留材质、UV、法线及显示器，贴图限制为 1024 × 1024；不依赖运行时减面。

| 内容 | 原始三角形 | 游戏副本三角形 |
| --- | ---: | ---: |
| 每把黑椅 | 49,208 | 4,574 |
| 每张桌子 | 10,212 | 2,859 |
| 48 桌 + 51 椅 | 2,999,784 | 370,506 |

lab_desk.tscn 与 lab_black_chair.tscn 使用少量 BoxShape3D 分别覆盖桌面、柜体、侧板、显示器、椅面、靠背和框架，避免每个机位重复查询原始高面数三角网格。桌椅仍然是实物障碍，保留桌下通行空间。原始桌模型不再额外生成未使用的网格碰撞。

主关卡 update_3d_render_scale() 根据窗口高度将纯 3D 渲染限制在 1080 像素高。窗口高度不超过 1080 时使用 100% 分辨率；更高时会降低 3D 清晰度以减少像素开销。CanvasLayer 界面和文字仍使用原始窗口分辨率，皮肤编辑器的独立预览视口不受影响。灯光、阴影、反射保持现有设置。

2026-12-08 在本机 Godot 4.7.2、2860 × 1686 窗口，以相机 (-30.25, 2.7, 6.8) 看向 (-22.9, 0.8, 12.0)，FOV 68，对比静态机房画面各采样 90 帧：
- 原版：中位帧耗时约 40.8 ms，约 24 FPS，P95 约 59.8 ms。
- 只减面仍约 38.0 ms；分辨率与全场景灯光开销仍显著。
- 减面 + 自适应 1080p 3D：中位约 22.3 ms，监控约 43 FPS，P95 约 25.6 ms。
- 数值仅用于同机同视角对比，其他硬件和位置会有差异。

## 重新生成模型

tools/optimize_lab_models.mjs 使用 glTF Transform 与 meshoptimizer，先焊接顶点再以误差上限减面，同时保留属性并缩小贴图。依赖版本见 tools/package.json。原始 GLB 不会被覆盖。

```powershell
npm install --prefix tools
node tools/optimize_lab_models.mjs
```

生成后让 Godot 扫描并重新导入。外部 PNG 是 Godot 从 GLB 提取的纹理及对应导入配置。

## 验证

```powershell
Godot --headless --path . --script res://tests/computer_lab_integration.gd --quit-after 3600
Godot --headless --path . --script res://tests/run_teacher_doors.gd --quit-after 3000
```

机房检查覆盖桌椅数量、面数预算、简单碰撞、桌面和座面高度、纵横通道的导航、实际按键进门和穿越行间、1440p 窗口的 3D 缩放及 720p 原生分辨率。16 项开关门与实际追捕检查同样通过。
