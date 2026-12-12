# 东走廊休息区

参照用户提供的东走廊、学院介绍墙、捐赠墙和校友照片墙照片，在主关卡东走廊北侧布置 4 组休息区。场景为 scenes/levels/east_corridor_lounge.tscn，实例挂在 LevelGeometry/走廊/EastCorridorLounge。

每组 1 张白色圆桌、3 把朝向桌子的围合式休闲椅，总计 4 张白桌、6 把绿椅和6把褐椅。白桌原模型自带小盆栽。位置如下（米）：

| 分组 | x | z | 对应墙面 |
| --- | ---: | ---: | --- |
| CollegeIntroductionSeating | 16.9 | -2.55 | 学院介绍 |
| DonorWallSeating | 26.3 | -2.45 | 捐赠纪念墙 |
| AlumniWestSeating | 34.6 | -2.45 | 校友照片墙西侧 |
| AlumniEastSeating | 41.3 | -2.55 | 校友照片墙东侧 |

模型来源为 assets/models/白色桌子、绿色椅子、褐色椅子中的 GLB，保持原材质和褐色改色结果。模型原点位于包围盒中心，因此在可复用桌椅场景中校正落地高度。椅子按 0.8 倍统一缩放；白桌横向1.1倍、竖向0.72倍。椅面开口原始朝向 +X，各椅按指向桌面的方向旋转。

场景封装：
- scenes/objects/lounge_chair_green.tscn
- scenes/objects/lounge_chair_brown.tscn
- scenes/objects/lounge_white_table.tscn

桌椅使用圆柱、盒形基础碰撞体，不生成高面数三角碰撞。16件模型原始几何合计约 77,716 个三角形，材质由 GLB共享。保留桌下与椅子前方空间，不遮挡展板或门洞。家具最前沿仍在 z=-0.9 以北，中间走廊可通行。原有保安封锁继续生效。

验证：
```powershell
Godot --headless --path . --script res://tests/corridor_lounge_integration.gd --quit-after 16000
```

检查包括数量、颜色分组、椅面朝向、落地高度、边界、面数预算、简单碰撞、桌面和座面实体、两条纵向助教导航路径、两处普通门洞的进出路径、WoodDoor_04_Left 固定锁门的导航阻断以及小猫实际按键走过全部休息区。东翼测试只暂停保安脚本的瞬移回退，生产规则没有改动。
