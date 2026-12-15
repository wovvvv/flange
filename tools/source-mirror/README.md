# 第三方源码自有镜像（`wovvvv/mirror-*`）维护工具

`tspi-rk3566-servo` 构建用到的 5 个第三方 git 源，全部镜像到 `wovvvv` 名下的**私有**
仓库，并在 `components/**/config.jsonnet` 里同时钉住 `branch` 与 `commit`：

| 配置里的 source 名 | 镜像仓 | 分支 | 配置文件 |
| --- | --- | --- | --- |
| `rockchip-kernel` | `wovvvv/mirror-rockchip-kernel` | `linux-6.1-stan-rkr5.1` | `components/platform/rockchip/config.jsonnet` |
| `rockchip-u-boot` | `wovvvv/mirror-rockchip-u-boot` | `next-dev-v2026.01` | 同上 |
| `rkbin` | `wovvvv/mirror-rkbin` | `develop-v2026.01` | 同上 |
| `device-tree-overlay` | `wovvvv/mirror-radxa-overlays` | `main` | `components/device-tree-overlay/config.jsonnet` |
| `radxa-firmware` | `wovvvv/mirror-radxa-firmware` | `main` | `components/board/tspi-rk3566/config.jsonnet` |

源 URL 统一写成 `ssh://git@ssh.github.com:443/wovvvv/mirror-*.git`（私有，需要该账号可读的
SSH 密钥）：容器内没有 `nc`/`socat`，直接写 `git@github.com` 会命中宿主
`~/.ssh/config` 的 `github.com` ProxyCommand 并失败；`ssh.github.com:443` 不经过该条目。

## 镜像形态：单提交快照

本机 `.build/sources/repos` 里的上游仓是 `--depth=1` 浅克隆，直接推送到 GitHub 会被拒绝
（缺父提交 `did not receive expected object ...`）。因此镜像仓里放的是**单提交根提交**：
- 树内容与上游对应 commit 的树完全一致；
- 提交说明保留上游原说明，并追加 `[flange mirror] snapshot of <upstream-url> @ <commit>`；
- 快照 commit SHA 是新生成的，**不是**上游 commit SHA。更新上游后要同步改配置里的 commit。

## 刷新镜像

```bash
# 先确认本机有私有仓读取/推送权限；刷新全部 5 个并推送：
tools/source-mirror/refresh-mirrors.sh --push
# 只刷新并推送一个源（不做网络推送时去掉 --push，产物在 .build/source-mirror/）：
tools/source-mirror/refresh-mirrors.sh --push rkbin
```

脚本从上游分支头浅克隆（`--depth=1`），生成 `<work-dir>/<name>-snapshot.git` 后，加 `--push`
会推到同名镜像仓分支。结束时打印形如：

```text
SNAPSHOT  rockchip-kernel  linux-6.1-stan-rkr5.1  <新commit>  upstream=https://github.com/flange-build/kernel.git@<上游commit>
```

把新的 `<新commit>`（若分支也变了，则连 `branch`）写到对应 `config.jsonnet` 的 source 描述里：
- `components/platform/rockchip/config.jsonnet`：`rkbin` / `rockchip-u-boot` / `rockchip-kernel`；
- `components/device-tree-overlay/config.jsonnet`：`device-tree-overlay`（对应源名 `radxa-overlays`）；
- `components/board/tspi-rk3566/config.jsonnet`：`radxa-firmware`。

改完 commit 并推 `flange`，构建时会因 source identity 变化重新编译该组件（内核/U-Boot 为重）。

## 本地缓存预热（仅慢网络环境可选）

新 source identity 首次构建会从镜像仓 clone；网络到 GitHub 很慢时，可先用本地快照镜像填缓存：

```bash
tools/source-mirror/seed-cache.sh --snapshot-dir ~/tspi/mirrors-snap
```

它调用 `flange --json target show` 读当前目标的 source 描述，按 `SourceManager` 同款算法算
`.build/sources/repos/<sha256>` 目录名，把本地 `<name>.git`（或 `<name>-snapshot.git`）clone
进去并把 origin 设成配置 URL，再校验 HEAD 等于配置 commit。SourceManager 发现目录存在且
HEAD 一致时不会 fetch；这节省一次数百 MB 的网络 clone，**不改变构建输入**。

## 备注

- 镜像仓是私有仓，GitHub Actions 已禁用，Dependabot 自动开的 PR 已关闭。
- 旧的本地 `kernel-mirror.git`（271 MB）已经是历史遗留，可删除。
- 其它板子/平台仍引用上游 radxa、allwinner、qcom、nvidia 等源；如也要自有化，按上表扩展
  `refresh-mirrors.sh` 的 UPSTREAM/BRANCH/MIRROR 映射并更新对应配置即可。