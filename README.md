# RK800 B1

一枚常驻 macOS 桌面的圆形铭牌。单击唤醒康纳，把鼠标从圆盘里移出去，他会收回视线，继续陪你。

[下载最新版](https://github.com/xyyylll/rk800-macos/releases/latest) · [观看 84 秒演示](https://github.com/xyyylll/rk800-macos/releases/download/v2.3.0/RK800-B1-Showcase.mp4) · Apple Silicon · macOS 14 或更高版本

![满意表情和冰蓝灯环，底部表情指示仅用于视频](docs/preview.png)

## 使用

下载 Release 中的 `RK800-B1-macOS-arm64.zip`，解压后打开 `RK800 B1.app`。应用使用本地 ad hoc 签名，未经过 Apple 公证。若系统限制运行，可按下方步骤从源码构建。

| 操作 | 效果 |
| --- | --- |
| 单击铭牌或头像 | 唤醒或关机，切换途中可反向 |
| 在圆盘内移动鼠标 | 视线平滑跟随，离开后恢复当前表情的自然视线 |
| 按住拖动 | 移动桌宠，松手不会触发开关 |
| 右键或菜单栏双圆图标 | 选择表情、演示一轮、修改灯色和尺寸、找回窗口或退出 |

平静、分析、疑惑、满意、惊讶、无语和休眠共用同一套头像轮廓。默认额角 LED 与外圈同步变色。休眠时仍显示头像。

### 摸摸头与对视

开机后选「自然待机」，不用按鼠标。

- 摸摸头时沿头发左右轻扫两个来回，康纳会先挑眉，再闭眼笑。按住鼠标仍是拖动。
- 对视时把鼠标停在双眼附近约 4 秒，他会移开视线，再看回来。移开鼠标后可以再次触发。关闭视线跟随后仍能摸头。
- 两种互动都会短暂显示「软件不稳定 ↑」。提示会避开屏幕边缘，允许鼠标穿透。灯色跟随表情时，额角与外圈同步变黄再恢复。手动指定的灯色会保留。

### 软件不稳定

在自然待机时摸头、对视或叫醒犯困的康纳，都会逐渐改变他的反应。连续重复同一种互动时，增幅会变小。数值和进度条始终隐藏。进度保存在本机，退出或长时间没有互动都不会减少。

留意他偶尔瞥向一旁、抬眼看自己的头发，或在闭眼时悄悄睁开一只眼的时刻。试着把鼠标移进圆盘，看看他会怎么回应。偶尔出现的对白会自动淡出。首次觉醒后，已解锁的小动作会保留。

### 自然待机

康纳会随机眨眼、偶尔连眨两下，也会左右张望、挑眉、轻轻皱眉或微笑。连续约 3～5 分钟没有与桌宠互动，他会慢慢犯困，额角和外圈一起变暗。判断依据仅限圆盘内的互动，不读取键盘或其他应用的活动。

- 鼠标移进圆盘或在盘内移动就能叫醒他。关闭视线跟随时仍可唤醒。
- 想立刻体验，可右键选择「演示犯困与唤醒」，等他闭眼再把鼠标移进圆盘。唤醒后恢复正常计时。
- 手选「休眠」会保持闭眼。要恢复自动行为，请选择「选择表情」中的「自然待机」。

默认直径 120 pt，另有 88、156、196 pt。应用在本机记住开关、位置、尺寸、视线跟随和灯色偏好。当前版本不读取 AI 会话，不连接 SSH，不设置登录启动。

## 本地构建

安装 Xcode Command Line Tools 后，在仓库根目录运行以下命令。构建脚本会自动检查签名，并在 60 Hz 和 120 Hz 时间步下运行交互和表情测试。摸头与对视另有 30 Hz 测试。

```bash
app=$(bash build.sh)
open "$app"
```

运行 `bash scripts/package.sh` 可生成 ZIP 和 SHA-256 校验文件。脚本还会解压安装包并复查签名和交互。

## 桌面演示

[v2.3.0 完整演示](https://github.com/xyyylll/rk800-macos/releases/download/v2.3.0/RK800-B1-Showcase.mp4) 共 84 秒，1512 × 982，60 fps。支持 MP4 章节的播放器可以直接跳转。

| 起点 | 内容 |
| --- | --- |
| 00:00 | 单击铭牌开机，依次切换七种表情，再单击头像关机 |
| 00:27.5 | 对视、偷看、求摸摸、连续摸头、装睡和首次觉醒 |

演示由应用的绘制代码生成，使用系统壁纸、模拟指针和预设的互动进度。底部章节名和动作字幕只出现在视频里。演示不会读取或修改本机进度。

### 以往版本

[v2.2.0](https://github.com/xyyylll/rk800-macos/releases/tag/v2.2.0) 提供三段 60 fps 交互预览。[摸头与对视](https://github.com/xyyylll/rk800-macos/releases/download/v2.2.0/RK800-Contact.mp4)展示了灯色变化和「软件不稳定 ↑」提示。[自然待机](https://github.com/xyyylll/rk800-macos/releases/download/v2.2.0/RK800-Idle.mp4)和[犯困与唤醒](https://github.com/xyyylll/rk800-macos/releases/download/v2.2.0/RK800-Doze.mp4)展示了日常小动作。预览中的操作引导和进度条只在视频中出现。

[v2.0.0](https://github.com/xyyylll/rk800-macos/releases/tag/v2.0.0) 保留了两段 30 秒、60 fps 的桌面演示。全景版保持 1512 × 982 的桌面比例，特写版在拖动后拉近镜头。视频使用应用的实际绘制代码、系统 Sonoma 壁纸和模拟指针，表情字幕仅在特写版出现。

如需自行导出，请在 macOS 图形会话中安装 FFmpeg 后运行以下命令。

```bash
app=$(bash build.sh)
bash scripts/export.sh "$app" build/RK800-B1-Showcase.mp4 --showcase
bash scripts/export.sh "$app" build/closeup.mp4
bash scripts/export.sh "$app" build/wide.mp4 --wide
bash scripts/export.sh "$app" build/interactions.mp4 --interactions
```

这是个人同人项目，与游戏官方无关联。
