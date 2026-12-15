// Rockchip 平台层配置：声明共享架构、构建能力和公共源码。
// Rockchip 平台配置 -- platform overlay
{
  platform: 'rockchip',
  vendor: 'rockchip',
  architecture+: {
    userspace: 'aarch64',
    kernel: 'arm64',
    bootloader: 'arm',
  },
  products: ['default'],
  variants: ['debug', 'release'],
  flash_tool: 'upgrade_tool',
  // 【源管控】5 个第三方源码均已镜像到自有公开仓 wovvvv/mirror-*（单提交快照，
  // 上游 URL 与 commit 记录在快照提交消息里），不再依赖第三方或他人仓库。
  // URL 用 HTTPS（公开仓匿名可读，容器内无需 SSH/凭据）；每个源同时钉住
  // branch 与 commit，保证构建可复现。升级时用 tools/source-mirror/ 刷新并同步三者。
  sources+: {
    rkbin: {
      url: 'https://github.com/wovvvv/mirror-rkbin.git',
      // rkbin 与 u-boot 版本对应：bootloader 切到 next-dev-v2026.01 后，
      // rkbin 同步切到 develop-v2026.01（含配套 DDR firmware / BL31 /
      // OPTEE blob）。详见 rk3566/config.jsonnet 的 bootloader.branch 注释。
      branch: 'develop-v2026.01',
      commit: 'ff8bbe3f8a07ce7a6b302d11cfb96eb8685ed1c9',
    },
    'rockchip-u-boot': {
      url: 'https://github.com/wovvvv/mirror-rockchip-u-boot.git',
      branch: 'next-dev-v2026.01',
      commit: '59d99efff4a1df52e6dab43042beceeb744ed68b',
    },
    'rockchip-kernel': {
      url: 'https://github.com/wovvvv/mirror-rockchip-kernel.git',
      branch: 'linux-6.1-stan-rkr5.1',
      commit: '8e13d2f7fe09941d48ca3be1b44dcf62f8eecd4b',
    },
  },
  rkbin: { source: { name: 'rkbin' } },
  rootfs+: {
    // recoveryctl 需要在 normal 系统中也能调用（`recoveryctl recovery`
    // 通过 reboot reason 从 normal 进入 recovery，由 `flange recovery enter`
    // 通过 ADB 触发）；flash/backup 子命令会在 normal 模式下硬性拒绝，安全。
    // adbd 已在 rootfs 基线层默认启用，这里只追加本层特有的包。
    custom_packages+: ['recoveryctl', 'flange-rootfs-grow'],
    // libdrm 用户态库 —— Mali GPU（panthor / mali_kbase）+ Rockchip VPU
    // （mpp）+ RGA 都通过 DRM render node / 私有 ioctl 与内核交互，需要
    // libdrm2 暴露的 ABI（drmGetDevice2 / drmIoctl 等）；libdrm-common
    // 是 libdrm2 的 dpkg 强依赖（提供 /usr/share/libdrm/）。ubuntu-base
    // tarball 不带，必须显式追加进 packages 基线。
    packages: ['libdrm2', 'libdrm-common'],
  },
  recovery: {
    enabled: true,
    packages: [
      // Recovery 维护系统（独立 rootfs，独立分区）默认开启；
      // 如某个板子存储紧张可在 board 配置覆盖 enabled: false。
      // SoC/board 层需在 partitions.entries 中提供 recovery 分区，
      // 否则 validate_config 会拒绝配置。
      // python3-yaml：usbmoded 的场景/gadget 配置是 YAML，recovery 同样
      // 装 adbd（经 build.deps 带入 usbmoded），缺它 dpkg 会因依赖不满足失败。
      'systemd', 'systemd-sysv', 'udev', 'dbus', 'python3', 'python3-yaml', 'util-linux',
      'e2fsprogs', 'dosfstools', 'parted', 'gdisk', 'zstd', 'coreutils',
      'ca-certificates',
    ],
    custom_packages: ['adbd', 'recoveryctl'],
    transport: 'adb',
    // raw 类型分区由设备端按 type 自动保护，这里补充 recovery 自身。
    protected_partitions: ['recovery'],
  },
  // AMP 协处理器固件（裸机 HAL / RT-Thread）默认全平台关闭；需要的板在 board
  // 配置 opt-in（如 tspi-rk3566 的 amp product）。启用时 SoC/board 须提供
  // amp.mode、amp.soc_project、amp.memory，并在 partitions.entries 提供非 raw
  // 的 amp 分区，否则 validate_amp 拒绝配置。
  amp: { enabled: false },
}
