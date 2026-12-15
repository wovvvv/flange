#!/usr/bin/env bash
# ==============================================================================
# 文件：tools/source-mirror/refresh-mirrors.sh
# 说明：刷新自有第三方源码镜像（wovvvv/mirror-*）的单提交快照。
#       上游源码是只读输入；镜像为根提交（无父提交），树内容与上游对应 commit 的树一致，
#       提交消息保留上游提交说明并追加 [flange mirror] 来源行。
#       之所以重建根提交：本机构建缓存里的上游仓是 --depth=1 浅克隆，浅克隆直接 push 会被
#       GitHub 拒绝（缺父提交 did not receive expected object）。
# 用法：
#   tools/source-mirror/refresh-mirrors.sh [--push] [--work-dir DIR] [source...]
#   source 省略时刷新全部 5 个：rockchip-kernel rockchip-u-boot rkbin radxa-firmware radxa-overlays
#   --push 会强制推送快照到 ssh://git@ssh.github.com:443/wovvvv/<镜像仓>.git 同名分支；
#          推送前请确认有该私有仓的 SSH 权限（ssh URL 不经过宿主 github.com 的 ProxyCommand，
#          容器内没有 nc 也能直连）。
#   刷新后打印的 commit 就是新快照 SHA，请同步更新 flange 配置：
#     components/platform/rockchip/config.jsonnet      rockchip-kernel / rockchip-u-boot / rkbin
#     components/device-tree-overlay/config.jsonnet    device-tree-overlay（快照源 radxa-overlays）
#     components/board/tspi-rk3566/config.jsonnet      radxa-firmware
# 作者：wovvvv  日期：2026-12-15
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK_DIR="${ROOT}/.build/source-mirror"
PUSH=0
SOURCES=()

usage() {
    sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
    case "$1" in
        --push) PUSH=1; shift ;;
        --work-dir)
            [ $# -ge 2 ] || { echo "--work-dir 需要目录参数" >&2; exit 2; }
            WORK_DIR="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        --*) echo "未知选项：$1（--help 查看用法）" >&2; exit 2 ;;
        *) SOURCES+=("$1"); shift ;;
    esac
done

# 源名键与镜像仓名的映射。注意 CONFIG 里的 device-tree-overlay 源在这里叫
# radxa-overlays：它是 radxa-overlays 仓库的快照，配置中对应 url/commit 需同步修改。
declare -A UPSTREAM=(
    [rockchip-kernel]="https://github.com/flange-build/kernel.git"
    [rockchip-u-boot]="https://github.com/radxa/u-boot"
    [rkbin]="https://github.com/radxa/rkbin"
    [radxa-firmware]="https://github.com/radxa-pkg/radxa-firmware"
    [radxa-overlays]="https://github.com/radxa-pkg/radxa-overlays.git"
)
declare -A BRANCH=(
    [rockchip-kernel]="linux-6.1-stan-rkr5.1"
    [rockchip-u-boot]="next-dev-v2026.01"
    [rkbin]="develop-v2026.01"
    [radxa-firmware]="main"
    [radxa-overlays]="main"
)
declare -A MIRROR=(
    [rockchip-kernel]="mirror-rockchip-kernel"
    [rockchip-u-boot]="mirror-rockchip-u-boot"
    [rkbin]="mirror-rkbin"
    [radxa-firmware]="mirror-radxa-firmware"
    [radxa-overlays]="mirror-radxa-overlays"
)
ORDER=(rockchip-kernel rockchip-u-boot rkbin radxa-firmware radxa-overlays)

if [ "${#SOURCES[@]}" -eq 0 ]; then
    SOURCES=("${ORDER[@]}")
else
    for s in "${SOURCES[@]}"; do
        [ -n "${UPSTREAM[$s]:-}" ] || { echo "未知源：$s（可选：${ORDER[*]}）" >&2; exit 2; }
    done
fi

mkdir -p "${WORK_DIR}"
for name in "${SOURCES[@]}"; do
    upstream="${UPSTREAM[$name]}"
    branch="${BRANCH[$name]}"
    repo="${MIRROR[$name]}"
    src="${WORK_DIR}/${name}-upstream"
    dst="${WORK_DIR}/${name}-snapshot.git"
    if [ ! -d "${src}/.git" ]; then
        echo "[${name}] 浅克隆上游 ${upstream} @ ${branch}"
        git clone --depth=1 --single-branch -b "${branch}" "${upstream}" "${src}"
    else
        git -C "${src}" fetch --depth=1 origin "${branch}"
        git -C "${src}" checkout -q --detach FETCH_HEAD
    fi
    commit="$(git -C "${src}" rev-parse HEAD)"
    tree="$(git -C "${src}" rev-parse 'HEAD^{tree}')"
    msg="$(git -C "${src}" log -1 --format=%B)"
    an="$(git -C "${src}" log -1 --format=%an)"
    ae="$(git -C "${src}" log -1 --format=%ae)"
    ad="$(git -C "${src}" log -1 --format=%aI)"
    rm -rf "${dst}"
    git init --bare -q "${dst}"
    newc="$(GIT_AUTHOR_NAME="${an}" GIT_AUTHOR_EMAIL="${ae}" GIT_AUTHOR_DATE="${ad}" \
        GIT_COMMITTER_NAME="${an}" GIT_COMMITTER_EMAIL="${ae}" GIT_COMMITTER_DATE="${ad}" \
        git -C "${src}" commit-tree "${tree}" -m "${msg}" \
        -m "[flange mirror] snapshot of ${upstream} @ ${commit}")"
    git -C "${src}" push -q "${dst}" "${newc}:refs/heads/${branch}"
    git -C "${dst}" symbolic-ref HEAD "refs/heads/${branch}"
    git -C "${dst}" remote add origin "ssh://git@ssh.github.com:443/wovvvv/${repo}.git"
    if [ "${PUSH}" -eq 1 ]; then
        echo "[${name}] 推送快照 → ${repo} @ ${branch}"
        git -C "${dst}" push --force origin "refs/heads/${branch}:refs/heads/${branch}"
    fi
    printf 'SNAPSHOT\t%s\t%s\t%s\tupstream=%s@%s\n' "${name}" "${branch}" "${newc}" "${upstream}" "${commit}"
done

echo "完成。未加 --push 时仅生成在 ${WORK_DIR}；新快照 commit 见上方 SNAPSHOT 行。"