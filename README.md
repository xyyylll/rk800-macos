# RK800 B1

一枚常驻 macOS 桌面的圆形铭牌。单击唤醒康纳，把鼠标从圆盘里移出去，他会收回视线，继续陪你。

[下载应用与演示视频](https://github.com/xyyylll/rk800-macos/releases/latest) · Apple Silicon · macOS 14 或更高版本

![满意表情和冰蓝灯环，底部表情指示仅用于视频](docs/preview.png)

## 使用

下载 Release 中的 `RK800-B1-macOS-arm64.zip`，解压后打开 `RK800 B1.app`。应用使用本地 ad hoc 签名，未经过 Apple 公证。若系统限制运行，可按下方步骤从源码构建。

| 操作 | 效果 |
| --- | --- |
| 单击铭牌或头像 | 唤醒或关机，切换途中可反向 |
| 在圆盘内移动鼠标 | 视线平滑跟随，离开后恢复当前表情的自然视线 |
| 按住拖动 | 移动桌宠，松手不会触发开关 |
| 右键或菜单栏双圆图标 | 选择表情、演示一轮、修改灯色和尺寸、找回窗口或退出 |

平静、分析、疑惑、满意、惊讶、无语和休眠共用同一套头像轮廓。默认额角 LED 与外圈同步变色。休眠时仍显示头像。选择「自然待机」可恢复眨眼、微笑和偶尔走神。

默认直径 120 pt，另有 88、156、196 pt。应用在本机记住开关、位置、尺寸、视线跟随和灯色偏好。当前版本不读取 AI 会话，不连接 SSH，不设置登录启动。

## 本地构建

安装 Xcode Command Line Tools 后，在仓库根目录运行以下命令。构建脚本会自动检查签名，并在 60 Hz 和 120 Hz 时间步下运行交互和表情测试。

```bash
app=$(bash build.sh)
open "$app"
```

运行 `bash scripts/package.sh` 可生成 ZIP 和 SHA-256 校验文件。脚本还会解压安装包并复查签名和交互。

## 桌面演示

Release 提供两段 30 秒、60 fps 的视频。全景版保持 1512 × 982 的桌面比例，特写版在拖动后拉近镜头。视频使用应用的实际绘制代码、系统 Sonoma 壁纸和模拟指针，表情字幕仅在特写版出现。

如需自行导出，请在 macOS 图形会话中安装 FFmpeg 后运行以下命令。

```bash
app=$(bash build.sh)
bash scripts/export.sh "$app" build/closeup.mp4
bash scripts/export.sh "$app" build/wide.mp4 --wide
```

这是个人同人项目，与游戏官方无关联。
