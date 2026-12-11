# 院楼照片墙面内容

根据用户在院楼内拍摄的照片，在现有院楼几何上增加 CampusWallDetails 独立子场景。入口：scenes/levels/prototype_geometry.tscn / CampusWallDetails，可分别展开 Lobby、EastCorridor、WestCorridor、DutyRoom、DoorSigns、ExitSigns 调整。

## 内容与对应关系

| 区域 | 内容 | 照片来源 |
| --- | --- | --- |
| 东走廊北墙 | 学院介绍、捐赠纪念墙、六边形校友照片墙 | 东走廊墙4、3、1 |
| 东走廊南墙 | 科研成果、实验设备与组织架构展示 | 东走廊墙2、5 |
| 西走廊南墙 | 管理信息与荣誉、历史沿革展板 | 西走廊墙1、2 |
| 大厅东墙 | 学院名称、电视、荣誉展示柜正面 | 大厅向东看 |
| 大厅北侧 | 两组公告栏、楼层导向、荣誉牌 | 大厅向北看 |
| 值班室 | 面向大厅的114门牌、室内制度牌与电视 | 值班室 |
| 木门及墙角 | 门牌、绿色双向逃生标识、疏散图 | 逃生标识1–3 |
| 玻璃大门上方 | 发光出口牌和门上提示条 | 成就大门 |

大厅总览、东西方向总览用于判断位置、朝向与高度。已有大厅 LED 屏、玻璃门、门框、家具和结构沿用现有建模。共 52 处内容，其中小型标识复用纹理；原有保安封锁不改变。

## 贴图处理

tools/build_campus_wall_textures.py 用 Pillow 和 NumPy 对展板四角做透视校正，只保留墙上的内容，不使用整张房间照片。校友照片墙去掉周围白墙背景。assets/campus_walls/sources.json 记录所用照片、四角和输出尺寸。

tools/build_campus_wall_scene.py 生成可编辑的静态场景与门牌贴图，assets/campus_walls/placement.json 保存每处名称、纹理、坐标、尺寸和角度。小号房间牌延续实景的浅底、深红标题条样式，使用现有门洞点位布置。

再生成：
```powershell
python -X utf8 tools/build_campus_wall_textures.py "D:/Desktop/院楼图片参考"
python -X utf8 tools/build_campus_wall_scene.py
```

原照片留在用户指定目录，不复制入项目。项目只保存裁切后的 PNG，及 Godot 导入配置。照片小字和部分反光区域的清晰度受原图限制，未臆造无法辨认的展板正文。

## 显示与性能

每处使用 QuadMesh 配浅色薄背板。校友拼图使用透明背景。纹理启用 mipmap，装饰网格关闭投影；绿色逃生指示仅使用自发光材质，不添加动态光源。全部为静态内容，无逐帧脚本、无新增 SubViewport 或相机、无新增碰撞体。门牌与门扇分离，开关门逻辑保持原样。

## 验证

通过 Godot AI 在主场景分别观察东走廊、西走廊、大厅东墙、值班室正面，修正值班室门牌朝向后重新生成。自动检查：
```powershell
Godot --headless --path . --script res://tests/campus_wall_integration.gd --quit-after 16000
```

覆盖52处纹理加载、6组分区、朝向、离地高度、关闭投影、无新增碰撞和渲染视口、实际开关门与东西走廊按键移动。东翼测试从原有保安封锁后方开始，测试期间只关闭保安脚本的越界回退，生产场景的保安规则没有修改。
