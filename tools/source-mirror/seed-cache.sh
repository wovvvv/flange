#!/usr/bin/env bash
# ==============================================================================
# 文件：tools/source-mirror/seed-cache.sh
# 说明：把本地快照镜像（<name>.git 或 <name>-snapshot.git）预热到
#       .build/sources/repos/<source-identity>，让 flange 在当前 commit 钉住时跳过网络 clone。
#       SourceManager 当 repo 已存在且 HEAD == 配置 commit 时不会 fetch；这只用于网络到
#       GitHub 很慢的机器，正常联网部署不需要。
# 用法：
#   tools/source-mirror/seed-cache.sh [--snapshot-dir DIR] [--target TARGET] [-h]
#   环境变量：TARGET（默认 tspi-rk3566-servo-debug）、SNAPSHOT_DIR（默认 ~/tspi/mirrors-snap）
#   本地快照文件名：rockchip-kernel.git / rockchip-u-boot.git / rkbin.git / radxa-firmware.git /
#                   radxa-overlays.git（或 <name>-snapshot.git，与 refresh-mirrors.sh 输出一致）
# 作者：wovvvv  日期：2026-12-15
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FLANGE="${FLANGE:-${ROOT}/.venv/bin/flange}"
TARGET="${TARGET:-tspi-rk3566-servo-debug}"
SNAPSHOT_DIR="${SNAPSHOT_DIR:-${HOME}/tspi/mirrors-snap}"

usage() { sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --snapshot-dir)
            [ $# -ge 2 ] || { echo "--snapshot-dir 需要目录参数" >&2; exit 2; }
            SNAPSHOT_DIR="$2"; shift 2 ;;
        --target)
            [ $# -ge 2 ] || { echo "--target 需要目标名" >&2; exit 2; }
            TARGET="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "未知选项：$1（--help 查看用法）" >&2; exit 2 ;;
    esac
done

if [ ! -x "${FLANGE}" ]; then
    FLANGE="$(command -v flange || true)"
fi
[ -n "${FLANGE}" ] && [ -x "${FLANGE}" ] || { echo "未找到 flange 可执行文件（先 source envsetup.sh）" >&2; exit 1; }

# 配置中的 source 名 → 本地快照目录名
declare -A SNAP=(
    [rockchip-kernel]="rockchip-kernel"
    [rockchip-u-boot]="rockchip-u-boot"
    [rkbin]="rkbin"
    [radxa-firmware]="radxa-firmware"
    [device-tree-overlay]="radxa-overlays"
)

TMP="$(mktemp)"
trap 'rm -f "${TMP}"' EXIT
"${FLANGE}" -C "${ROOT}" --target "${TARGET}" --json target show > "${TMP}"

ROWS="$(python3 - "${TMP}" <<'PY'
import hashlib, json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))["data"]["config"]
for name, desc in sorted((cfg.get("sources") or {}).items()):
    payload = json.dumps(desc, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
    ident = hashlib.sha256(payload).hexdigest()
    print("\t".join([name, ident, desc.get("url", ""), desc.get("branch", "") or "-", desc.get("commit", "") or "-"]))
PY
)"

REPO_ROOT="${ROOT}/.build/sources/repos"
mkdir -p "${REPO_ROOT}"
while IFS=$'\t' read -r name ident url branch commit; do
    [ -n "${name}" ] || continue
    snap="${SNAP[$name]:-}"
    if [ -z "${snap}" ]; then echo "跳过未映射源 ${name}"; continue; fi
    if [ "${commit}" = "-" ]; then echo "跳过未钉 commit 的源 ${name}（请先在配置中钉住 commit）"; continue; fi
    dst="${REPO_ROOT}/${ident}"
    if [ -e "${dst}" ]; then echo "跳过 ${name}（目标目录已存在）"; continue; fi
    src=""
    for cand in "${SNAPSHOT_DIR}/${snap}.git" "${SNAPSHOT_DIR}/${snap}-snapshot.git"; do
        if [ -d "${cand}" ]; then src="${cand}"; break; fi
    done
    if [ -z "${src}" ]; then echo "缺少本地快照镜像：${SNAPSHOT_DIR}/${snap}.git（跳过 ${name}）"; continue; fi
    if [ "${branch}" = "-" ]; then
        git clone -q "${src}" "${dst}"
    else
        git clone -q --branch "${branch}" "${src}" "${dst}"
    fi
    git -C "${dst}" remote set-url origin "${url}"
    head="$(git -C "${dst}" rev-parse HEAD)"
    if [ "${head}" != "${commit}" ]; then
        echo "HEAD=${head} 与配置 commit=${commit} 不一致（${name}），放弃；请刷新快照或整源重新构建" >&2
        rm -rf "${dst}"
        exit 1
    fi
    echo "已预热 ${name} → ${dst} @ ${head}"
done <<< "${ROWS}"