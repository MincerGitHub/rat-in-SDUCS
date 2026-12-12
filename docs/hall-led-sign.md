# 大厅滚动标语屏

主关卡中央大厅的 HallLEDSign 位于大厅入口看向保安室尽头的高处，中心世界坐标 (0.0418, 3.35, 5.398198)，与 Room340GlassWalls/Panel_020 的 z 坐标对齐，正面朝向大厅入口（+Z），与鼎和 AED 同在中央大厅。外框宽约 10.9 米，高 0.98 米，底边 2.86 米，顶边 3.84 米，低于吊顶约 0.16 米。装饰屏无地面碰撞，不改变入口或任务交互。

参照提供的实景照片：黑色长条外壳、细金属边框、红色 LED 点阵中英文、左侧日期与星期、右侧模拟时钟。

每组标语停留 12 秒，随后用 3 秒向上翻滚切换；当前整组中英文从上方离开，下一组从下方进入，每 45 秒完成一轮：
1. 计算机科学与技术学院欢迎您！ / Welcome to School of Computer Science and Technology
2. 为天下储人才  为国家图富强 / Reserve Talents for the World, Seek Prosperity for the Nation
3. 学无止境  气有浩然 / Noble in Spirit, Endless in Knowledge

scenes/objects/hall_led_sign.tscn 保存可复用屏幕。scripts/systems/hall_led_sign.gd 为 @tool 脚本，编辑器与游戏中都显示系统本地日期及时间，Timer 每秒更新一次指针，不使用逐帧脚本。

标语绘制在 assets/hall_led/slogans_atlas.png（3072 × 990），shader 按三行贴图滚动，不新增 SubViewport、相机、动态灯光或全场景反射。点阵在远距离自动融合，减少闪烁；7 个 MeshInstance3D 加一个 Label3D，全部装饰网格关闭投影。

文字贴图可用 tools/build_hall_led_atlas.py（Pillow）重新生成；默认读取本机楷体与 Times 字体，--chinese-font / --english-font 可替换字体路径，字体文件不会随资源复制。

验证：在 Godot 4.7.2 中运行主场景，正面及斜角确认屏幕位置、文字、钟面与红字效果。用 shader preview_time 定位到 13.5 秒确认翻滚中间帧、15 秒确认下一组完整显示，再恢复 preview_time=-1 的自动播放；位置与保安室尽头 z 坐标一致、正面朝向入口；秒针在 1.1 秒检查内前进，日期与系统对应，无额外 SubViewport，运行日志没有本次新增脚本或 shader 错误。
