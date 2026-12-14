# /opt/amp —— AMP 固件投放目录

本目录对普通用户 `flange` 可写（0775），用于把 `amp.img` 直接 scp 上板。

## 用法

```bash
# 1) 本机上传（无需 sudo）
scp output/amp.img flange@<板卡IP>:/opt/amp/amp.img

# 2) 让新固件生效（写 amp 分区并重启）
ssh -t flange@<板卡IP> 'sudo amp-apply'

# 只想写分区、稍后手动重启：
ssh -t flange@<板卡IP> 'sudo amp-apply --no-reboot'
```

## 为什么必须重启

`amp.img` 是 FIT 镜像，只有 **U-Boot 启动时**才会按 GPT 分区名 `amp` 读取、
加载到 DDR `0x07000000` 并拉起 CPU3。Linux 运行期没有加载通道
（`/dev/mem` 对该 no-map 保留区返回 EFAULT），所以写完分区必须重启才生效。

## 自动化：scp 后直接 reboot

本镜像安装了 `amp-apply.service`（`WantedBy=shutdown.target`）：
关机/重启时若存在 `/opt/amp/amp.img`，会自动与 amp 分区比对，
内容不同才写入。因此也可以：

```bash
scp output/amp.img flange@<板卡IP>:/opt/amp/amp.img
ssh -t flange@<板卡IP> 'sudo reboot'      # 重启过程中自动刷入
```

> 注意：关机阶段写 eMMC 属于"尽力而为"。若断电导致 amp 分区写坏，
> U-Boot 只会拉起从核失败，Linux 仍可正常启动，重新上传即可恢复。
> 对可靠性要求高的场合请用 `sudo amp-apply` 显式执行（带备份与回读校验）。
