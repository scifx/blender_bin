# Blender Linux 二进制环境

仓库内包含 Blender **5.3.1 Release Candidate**（`v53.4b8eadc69428`，Linux x86_64）发行归档的 12 个分片，总计约 388 MB；另有 headless 运行库和可选的约 59 MB Debian 12 amd64 Xvfb/Mesa 图形测试包。默认一键流程不调用 APT，不需要 root、外网下载或 Conda，即可解压并启动 headless Blender。需要验证真实窗口和 EEVEE 软件渲染时，可额外运行 `./setup.sh --gui-smoke`，同样不需要 APT 或 root。

> 这是 Linux x86_64 candidate 构建，不适用于 macOS、Windows 或 ARM。仍要求宿主机有兼容的 glibc。headless CPU 流程不需要显示服务；仓库提供的 Xvfb + Mesa llvmpipe GUI 验收不需要物理 GPU。日常桌面显示或硬件 GPU 渲染仍由宿主机的显示服务和驱动负责。

## 快速开始

```bash
git clone https://github.com/scifx/blender_bin.git
cd blender_bin
./setup.sh
```

`setup.sh` 会：

1. 校验 `part00`–`part11`，合并并校验 Blender 压缩包 SHA-256；
2. 将 Blender 解压到忽略目录 `.blender/`；
3. 检查 Blender 二进制的动态库；缺库时校验并解开仓库自带的 Debian 12 amd64 `.deb` 包到 `.blender-runtime/`（不写入 `/usr`）；
4. 用实际 Blender 执行无界面 CPU Cycles PNG 和 FFmpeg/H.264 MP4 冒烟测试。

看到 `BLENDER_SMOKE_OK 5.3.1 Release Candidate`、`BLENDER_CYCLES_RENDER_OK` 和 `BLENDER_FFMPEG_SMOKE_OK` 即表示 Blender 启动、`bpy` 导入、CPU Cycles 静帧渲染和小型 MP4 动画输出通过。对应脚本为 [`tests/headless_smoke.py`](tests/headless_smoke.py) 和 [`tests/video_smoke.py`](tests/video_smoke.py)。默认流程不调用 APT；只需 headless 时到此即可。

### 验证图形界面和 EEVEE

从仓库根目录运行：

```bash
./setup.sh --gui-smoke
```

此路径面向 Debian 12 amd64，要求宿主机已有 `dpkg-deb`、`python3` 和 `timeout` 命令。脚本会校验 `vendor/debian12-gui-amd64/` 的 SHA-256，将 73 个 Debian 12 amd64 Xvfb/Mesa 包解到忽略目录 `.blender-gui-runtime/`（约 230 MB 解压空间），不安装到 `/usr`，不需要 root、APT 或额外下载。Debian Xvfb 硬编码调用系统路径 `/usr/bin/xkbcomp` 和 `/usr/share/X11/xkb`；setup 会复制 Xvfb 并只替换该副本中的等长路径字符串，让它使用本地解出的编译器与键盘映射，不依赖系统目录或 `LD_PRELOAD`。随后它会：

1. 若当前没有 `$DISPLAY`，用 Xvfb 创建 1600×1000×24 的虚拟显示；若已有 `$DISPLAY`，使用当前显示；
2. 以非后台模式启动 Blender，运行事件循环 GUI 检查并自动退出；
3. 设置 Mesa llvmpipe/EGL 软件渲染环境，以 EEVEE 渲染一张 64×64 PNG，并检查文件非空。

成功标志分别是 `BLENDER_GUI_SMOKE_OK` 和 `BLENDER_EEVEE_SMOKE_OK`，且整体 `./setup.sh --gui-smoke` 退出码为 0。脚本为 [`tests/run-gui-smoke.sh`](tests/run-gui-smoke.sh)、[`tests/gui_smoke.py`](tests/gui_smoke.py) 和 [`tests/eevee_smoke.py`](tests/eevee_smoke.py)。Mesa/无 GPU 环境可能打印 `EGL_BAD_MATCH` 或 Vulkan 初始化警告；单看警告不能判定失败，须检查上述成功标志和退出码。这验证的是 Debian 12 下的软件图形路径，不代表物理 GPU、显卡驱动或生产性能测试。

`--gui-smoke` 不会调用 APT。若管理员希望把 `requirements-apt.txt` 中的运行库装进系统，可另行运行 `./setup.sh --install-apt`；这需要可达的 Debian/Ubuntu APT 源和可用的非交互 sudo/root。`--install-apt` 不是运行仓库自带 Xvfb/Mesa 验收包的前置条件。`--skip-deps` 是默认不调用 APT 的同义选项。

### 可选：在浏览器里交互 Blender

`--gui-smoke` 是脚本化本地验收，不提供远程桌面。若偶尔需要从浏览器点选/输入，可启用独立的可选 `webgui/`：它复用上面的 Xvfb/Mesa 运行时，另用仓库内校验过的 Debian 12 包和 noVNC 静态文件补齐 x11vnc、websockify 等依赖；无需 root、APT 或外网，也不改变默认安装流程。

先按顺序准备本地 GUI 和浏览器 VNC 依赖（Debian 12 amd64；需要宿主机提供 `python3`、`dpkg-deb`、`sha256sum` 和 `tar`）：

```bash
./setup.sh --gui-smoke   # 准备 Xvfb/Mesa，并完成 GUI/EEVEE smoke
./webgui/setup.sh        # 校验并解包可选 x11vnc/websockify/noVNC 依赖
```

启动方式二选一：

- **Arena 预览：**运行 `./webgui/serve.sh`。它会保持前台运行；另开终端执行 `./webgui/verify.sh`。停止服务时在 Arena 停止该进程或按 Ctrl+C。
- **普通终端：**运行 `./webgui/start.sh`，待服务就绪后执行 `./webgui/verify.sh`；完成后运行 `./webgui/stop.sh`。

服务启动后只需打开 Arena 的 **TCP 6080 预览**。5900 是仅供本机 websockify 转发的 VNC 端口，绑定 localhost；Arena 若提示它不可预览属于预期，不要尝试打开 5900。noVNC 首页会自动连接 Blender；验证脚本的 `VNC_INPUT_OK` 表示 F3 按键已经经 WebSocket/RFB 送到 Blender。若系统没有 `ffmpeg`，只有可选 X11 截图大小检查会显示 WARN，不影响键盘链路验收。详细设置见 [`webgui/README.md`](webgui/README.md)。

**安全：**VNC 端无密码且仅监听 loopback；6080 WebSocket 入口没有应用登录认证。只在私有、受认证的 Arena 预览中使用，切勿公开暴露 6080。

## 启动 Blender

请通过 `run-blender.sh` 启动。包装器会把 vendored 共享库路径加入 `LD_LIBRARY_PATH`。

在已经登录的 Linux 桌面终端启动交互式 Blender 窗口：

```bash
./run-blender.sh --factory-startup
```

窗口关闭前进程会保持运行。没有桌面显示器、只想确认 GUI/Xvfb/EEVEE 路径时，使用上一节的 `./setup.sh --gui-smoke`；不要给交互式 GUI 命令加 `--background`。

无显示器/CI 的 headless 模式：

```bash
./run-blender.sh --background --factory-startup \
  --python-expr "import bpy; print(bpy.app.version_string)"
```

需要重新解压 Blender 时：

```bash
./setup.sh --force
```

`.blender/`、`.blender-runtime/` 和 `.blender-gui-runtime/` 都是安装时生成目录，已加入 `.gitignore`。headless 运行库 `.deb` 和校验清单保存在 [`vendor/debian12-amd64/`](vendor/debian12-amd64/)，总共约 520 KB；每个包的 SHA-256 都与 Debian Bookworm 对应包下载页面公布的指纹一致，见该目录的 README 和 `SHA256SUMS`。

给后续 AI agent 的逐步操作、验收标志和修改依赖注意事项见 [`AGENTS.md`](AGENTS.md)。

## 依赖和范围

- APT 包名清单：[`requirements-apt.txt`](requirements-apt.txt) 包括桌面运行库及可选 Xvfb/Mesa 软件渲染栈。`./setup.sh --gui-smoke` 使用仓库内的图形包，不需要 APT；只有希望把依赖安装到系统时才用 `./setup.sh --install-apt`（需在线 Debian/Ubuntu 与 sudo/root）。
- `vendor/debian12-amd64/` 的九个 Debian 12 amd64 `.deb` 覆盖 Blender 原生程序启动时缺失的 X11、XKB 和 OpenGL loader/GLVND 库；`vendor/debian12-gui-amd64/` 另含 73 个 Debian 12 软件图形运行包（约 59 MB 压缩），用于 Xvfb、Mesa EGL/llvmpipe 和 EEVEE GUI 验收。两组包都只解到仓库本地忽略目录，不会修改系统。
- Debian 12 / glibc 2.36 上已验证 headless 启动、CPU Cycles 静帧和内置 FFmpeg MP4。可选的 GUI bundle 带完整 Mesa llvmpipe 栈；`./setup.sh --gui-smoke` 已验证非后台窗口和 EEVEE 软件渲染，不需要物理 GPU。日常交互式桌面仍需要宿主机的 X11/Wayland 显示服务；使用物理 GPU 渲染则需要对应的宿主机驱动。`libegl1` + `libegl-mesa0` 两个包单独不足以提供 llvmpipe 的完整依赖，不能单独当成 EEVEE 解决方案。
- PyPI 的 `bpy` 是 Blender Python 模块，不是独立的 Blender 命令行程序，而且仍要求这些系统运行库；单独 `pip install bpy` 不能替代本仓库提供的运行库包。

## 手动恢复

通常直接运行 `./setup.sh` 即可。如果只需恢复 Blender 归档：

```bash
sha256sum --check checksums.sha256
cat part{00..11} > /tmp/blender.tar.xz
echo '7cca8092cb8beeabc8e02d185cadeaa3baefd20c4d0b1f697d174e958c9fb598  /tmp/blender.tar.xz' | sha256sum --check
mkdir -p .blender
tar -xJf /tmp/blender.tar.xz -C .blender
```

合并后的归档 SHA-256：

```text
7cca8092cb8beeabc8e02d185cadeaa3baefd20c4d0b1f697d174e958c9fb598
```
