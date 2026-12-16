# blender的可执行文件

仓库以分片形式分发 388MB 的 Blender Linux 压缩包（受 GitHub 单文件限制，拆为 12 个分片，每个均小于 50MB，对方下载后合并还原即可使用）。

## 分片说明
- part00 ~ part10：各 33MB
- part11：25MB

## 获取分片
```bash
git clone https://github.com/scifx/blender_bin.git
```
或直接下载仓库中的 part00~part11 文件。

## 合并还原
```bash
cat part00 part01 part02 part03 part04 part05 part06 part07 part08 part09 part10 part11 > blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release.tar.xz
```
合并后即为完整的原压缩包，解压即可使用（`tar -xJf blender-...tar.xz`）。

## 校验指纹（sha256sum）
合并后的完整包指纹（用于校验合并结果）：

```
7cca8092cb8beeabc8e02d185cadeaa3baefd20c4d0b1f697d174e958c9fb598
```

分片指纹（可选逐段核对）：

```
part00  2a6b1e393eb45ac0aec0d7b113d813e48dfd0a9db00a19bdf01cf779dc42c191
part01  e450425b2de130ce8486204e8cc85d13bcd20ae1d5934f2dfab826e2d6a9cf27
part02  6ce717fff4bf8fc34371703fd300fd9452098ed12424a3faa2a388b397f4ea01
part03  fc04e98c59fd80c52aab18e667ba7c5be1574ef8b3a22a602c3460da988ad046
part04  30c0c00b9193dabc4a94838d9f09cfc622543c643c36c9a83f55982a71f5c90a
part05  eaf03f769a846f38707bd6ad0bf25e78ba661f529e00d318b4493ab78fe0dd7f
part06  4ac4b9479852ea5183c2a7685284bafc5daf77e6eed72e4a33ffb9ff01d175bd
part07  bfb497d022dde3eb0dfabce8c32d616c68fe65901d84c96c3c04a25eac8da24d
part08  760b505e93037cdf7e31c82f7cd32b05c7637f71937ae446436e82f443a8a874
part09  f679d9fee4e8310bd7ef64a40fe4bf0eff526350c748d7123d8516a6e5c52f8b
part10  7616541646c810e2c7294248648cc7016b9e7723d7a2eb9d9328499e35e0c33f
part11  6a8f6ea24823ceef8ab87c11db084f8b3b39a3ec7d03dc9fccd011d34d62ad68
```

校验命令：
```bash
sha256sum blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release.tar.xz
```
输出应恰好为：
```
7cca8092cb8beeabc8e02d185cadeaa3baefd20c4d0b1f697d174e958c9fb598  blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release.tar.xz
```
与上述完整包指纹一致，即合并结果正确。
