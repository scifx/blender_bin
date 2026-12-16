# Blender Linux 二进制环境

仓库内包含 Blender **5.3.1 Release Candidate**（`v53.4b8eadc69428`，Linux x86_64）发行归档的 12 个分片，总计约 388 MB。仓库同时携带可验证的 Debian 12 amd64 运行库包。默认一键流程不调用 APT，不需要 root、外网下载或 Conda，即可解压并启动 headless Blender。

> 这是 Linux x86_64 candidate 构建，不适用于 macOS、Windows、ARM。仍要求宿主机有兼容的 glibc；GUI 还需要桌面显示服务及显卡驱动。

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
4. 用实际 Blender 执行无界面 Python 冒烟测试。

看到 `BLENDER_SMOKE_OK 5.3.1 Release Candidate` 和 `BLENDER_CYCLES_RENDER_OK` 即表示 Blender 已启动、可导入 `bpy`，并完成了 CPU Cycles PNG 渲染。冒烟脚本位于 [`tests/headless_smoke.py`](tests/headless_smoke.py)。默认不调用 APT；如需 GUI 的额外系统图形栈，并且机器可访问 Debian/Ubuntu 软件源，可选择：

```bash
./setup.sh --install-apt
```

仅 headless 使用时直接 `./setup.sh` 即可；`--skip-deps` 保留为同义选项。

## 启动 Blender

请通过 `run-blender.sh` 启动。包装器会把 vendored 共享库路径加入 `LD_LIBRARY_PATH`：

```bash
./run-blender.sh
```

无显示器/CI 的 headless 模式：

```bash
./run-blender.sh --background --factory-startup \
  --python-expr "import bpy; print(bpy.app.version_string)"
```

需要重新解压 Blender 时：

```bash
./setup.sh --force
```

`.blender/` 和 `.blender-runtime/` 都是安装时生成目录，已加入 `.gitignore`。实际运行库 `.deb` 和校验清单保存在 [`vendor/debian12-amd64/`](vendor/debian12-amd64/)，总共约 520 KB；每个包的 SHA-256 都与 Debian Bookworm 对应包下载页面公布的指纹一致，见该目录的 README 和 `SHA256SUMS`。

给后续 AI agent 的逐步操作、验收标志和修改依赖注意事项见 [`AGENTS.md`](AGENTS.md)。

## 依赖和范围

- APT 包名清单：[`requirements-apt.txt`](requirements-apt.txt) 包括桌面运行库及可选 Xvfb/Mesa 软件渲染栈。仅需 headless 时不调用 APT；`./setup.sh --install-apt` 可在在线 Debian/Ubuntu 上安装这些系统依赖。
- 本仓库 vendored 的九个 Debian 12 amd64 `.deb` 覆盖当前 Blender 二进制启动所缺失的 X11、XKB 和 OpenGL loader 库及 GLVND。它们只解到仓库本地运行目录，不会修改系统。
- Vendored 运行库已在 Debian 12 / glibc 2.36 上验证 **headless 启动**。GPU 渲染或 GUI 还需要宿主机的 Mesa/显卡驱动；GUI 需要 X11/Wayland 显示服务。虚拟桌面测试还需要 `xvfb`，这不是本仓库 headless 冒烟测试的要求。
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
