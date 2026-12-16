# webgui — 可选附加：在浏览器里操作 Blender

**定位：附加可选项，不属于默认验收。** 默认流程（`./setup.sh`、`./setup.sh --gui-smoke`）不依赖本目录任何东西；
删掉 `webgui/` 和 `vendor/debian12-webgui-amd64/`、`vendor/novnc/` 对仓库其它功能没有任何影响。

它解决的问题：`--gui-smoke` 只能证明「窗口能开、EEVEE 能渲」，但过程是脚本跑完就退出，人看不到也点不到。
本目录把同一套 GUI 运行时接到 `x11vnc + noVNC` 上，用浏览器就能真的去点、去拖、去按快捷键。

## 前置与完整配置顺序

适用目标是 Debian 12 amd64。宿主机需有仓库主流程要求的基础工具，以及 `python3`、`dpkg-deb`、`sha256sum`、`tar`；无需 sudo、APT、pip 或外网。严格按以下顺序运行：

```bash
./setup.sh --gui-smoke   # 校验/准备仓库内 Xvfb + Mesa，并跑 GUI/EEVEE smoke
./webgui/setup.sh        # 校验/解包 VNC、websockify、noVNC 依赖
```

`webgui/setup.sh` 会检查本地 Python 是否能导入 vendored websockify、验证 noVNC 文件完整性，并用 `ldd` 检查 x11vnc/xdotool 的本地共享库闭包。websockify 使用宿主机 Python 3 标准库；可选的 NumPy 加速未打包，缺少时会有性能提示，但功能可用（本项目的 WebSocket/RFB 输入验收已覆盖此路径）。

本目录**不重复打包** Xvfb 和 Mesa，只补 GUI 运行时里没有的部分：

| 附加包 | 作用 |
| --- | --- |
| `x11vnc` `libvncserver1` `libvncclient1` `liblzo2-2` `libxdamage1` | 把 X 画面导出为 RFB |
| `xdotool` `libxdo3` `libxtst6` | 验收时注入真实键鼠事件 |
| `python3-websockify` | RFB → websocket（纯 Python，不需要 pip） |
| 其余 25 个基础库包 | `x11vnc` 自身链接的 TLS / SASL / JPEG / Avahi / systemd 等闭包 |
| `novnc-1.5.0.tar.gz` | 浏览器端 VNC 客户端 |

合计约 10 MB（34 个 deb + noVNC 源码包），全部校验后解到忽略目录 `.blender-webgui-runtime/`，
**不写 `/usr`、不需要 root、不需要 APT、不需要外网**。

依赖是**闭合**的：`ldd` 只会在本目录和 GUI 运行时里找得到全部 soname，留给宿主机的只剩
glibc（`libc` / `libm` / `ld-linux`）——与仓库其它部分要求的一致。早先只带 9 个包时，
极简沙箱会在 `libavahi-client.so.3`、`libssl.so.3` 这类库上失败，现已一并补齐。

## 启动、验证、停止

**Arena 预览（推荐）：**`serve.sh` 是前台守护进程，启动后不会返回命令提示符；在另一个终端执行验证：

```bash
./webgui/serve.sh
# 另开终端：
./webgui/verify.sh
```

服务由 Arena 停止按钮或 Ctrl+C 收尾。也可以普通终端方式启动（脚本会把服务进程放到后台并返回）：

```bash
./webgui/start.sh
./webgui/verify.sh
./webgui/stop.sh
```

若验收失败，先查看 `.blender-webgui-runtime/logs/` 中对应日志；可再次运行 `./webgui/setup.sh` 校验/修复依赖，再启动和验证。打开 **6080** 端口即进入 noVNC，首页会自动跳到 `vnc.html?autoconnect=1&reconnect=1&resize=scale&path=websockify`。Arena 可能同时检测到 **5900** 并提示它只绑定 localhost、不能作为预览；这是预期行为：5900 是仅供本机 websockify 转发的私有 RFB 端口，不要打开它，浏览器只用 6080。

可覆盖的环境变量：

| 变量 | 默认 | 说明 |
| --- | --- | --- |
| `GEOMETRY` | `1280x720` | 虚拟屏幕尺寸；调大更清楚但软渲染更慢 |
| `DISPLAY_TARGET` | `:99` | 私有 X display 编号 |
| `VNC_PORT` | `5900` | 仅监听 loopback（`127.0.0.1` / `::1`） |
| `WEB_PORT` | `6080` | noVNC 对外端口 |
| `WEB_BIND` | `0.0.0.0` | websockify 监听地址；Arena 预览须使用 `0.0.0.0` |
| `SCENE` | 空（默认启动场景） | 要打开的 `.blend` |

## 验收输出

```
PASS  X display up (1280 720)
PASS  Blender window — Blender 5.3.1 Release Candidate
PASS  VNC server speaks RFB (RFB 003.008)
PASS  noVNC page served (HTTP 200 /vnc.html)
PASS  websocket upgrade 101 and RFB payload arrives
PASS  VNC_INPUT_OK 1280x720 bpp=32 ...
WARN  ffmpeg unavailable; skipped optional X11 screenshot-size check
ACCEPTANCE: PASS
```

前 5 项验证 X、RFB、HTTP 与 WebSocket 链路；`VNC_INPUT_OK` 是通过 WebSocket/RFB 发送 F3 并观察 framebuffer 变化，证明远程键盘输入确实到达 Blender（不是只对本地 X display 使用 xdotool）。若系统装有 `ffmpeg`，额外做一次 X11 截图尺寸检查；没有时只跳过该可选检查。

## 交互提示（给第一次用的人）

- 左键 = 选择；`G` 移动；右键 / `Esc` 取消
- 旋转视角优先用右上角的坐标轴球拖动（笔记本常没有中键）
- `F3` 命令搜索、`F12` 渲染；默认场景是 1920×1080，双核渲染要几分钟，可先把 Output 的 Resolution % 调到 50
- 没有窗口管理器：窗口固定在左上角、不能拖动/最小化，这是预期行为

## 安全与限制

- VNC **无密码**，但 `x11vnc -localhost` 只监听 loopback（当前环境包含 `127.0.0.1` 和 `::1`），外部只能经 websockify 的 HTTP 端口进来。
  不要在没有反代和鉴权的情况下把这个端口暴露到公网。
- 纯 CPU 软渲染：1280×720 下菜单/切换工作区有 0.5–2 s 迟滞；EEVEE 视口首帧要编译着色器（约 40 s）。
- 渲染质量与 headless 完全一致（CPU Cycles），慢的只是视口。
- 依赖 noVNC 1.5.0 的静态文件；升级时替换 `vendor/novnc/` 中的 tarball 并更新 `SHA256SUMS`。
