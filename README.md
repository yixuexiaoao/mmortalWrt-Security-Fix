# ImmortalWrt-Security-Fix v1.1.0

为红米 AX6000（OpenWrt U-Boot layout）和红米 AX6（stock layout）上的 ImmortalWrt 24.10.7 提供 uhttpd 安全修复 IPK。无需升级为 25.12，也不混装其他发行版的 APK。

## 适用范围

| 项目 | 固定参数 |
|---|---|
| 固件 | ImmortalWrt 24.10.7 |
| Revision | r34055-54f94ca5b1e3 |
| 内核 | 6.6.159 |
| 架构 | aarch64_cortex-a53 |
| 原软件包 | 2025.07.06~7e64e8ba-r5 |
| 修复源码 | 93b05e0b65d91c23c5aa8fdde378df1f174ec71d |
| 新包 | 2026.11.05~93b05e0b-r1 |

| 设备 | 设备标识 | 独立 SDK 目标 | 对应 artifact |
|---|---|---|---|
| Redmi AX6000 U-Boot | `xiaomi,redmi-router-ax6000-ubootmod` | mediatek/filogic | AX6000 |
| Redmi AX6 stock | `redmi,ax6-stock` | qualcommax/ipq807x | AX6 |

安全公告：[GHSA-788h-w5m4-j5xv](https://github.com/openwrt/uhttpd/security/advisories/GHSA-788h-w5m4-j5xv)。该问题可能使能访问 LuCI 的未授权客户端获得 root 权限。

## 编译

1. 打开本仓库 **Actions → Build uhttpd security IPKs (24.10.7) → Run workflow**。
2. 等待所有步骤成功。只下载成功运行的 Artifacts。
3. 按设备下载 `ImmortalWrt-24.10.7-AX6000-uhttpd-fix-v1.1.0` 或 `ImmortalWrt-24.10.7-AX6-uhttpd-fix-v1.1.0`；禁止混用。
4. 解压，阅读 [INSTALL.md](INSTALL.md)，先执行预检。**不要使用失败或未完成的编译产物。**

GitHub Actions 推送相关文件时也会自动触发。Windows WSL2 x86_64/Linux 用户可在安装 workflow 中列出的依赖后执行 `bash scripts/build.sh ax6000` 或 `bash scripts/build.sh ax6`（每次用干净的构建目录）。

## 安全与兼容性

- 使用官方 24.10.7 SDK 的 SHA256 校验清单；固定正式版标签的基础提交。
- 原本 17 个安全回补补丁均须与新版上游对应提交的实际增删代码一致，且对应提交须属于修复版历史；不一致即终止。
- 在原 24.10.7 SDK 中重编译 **官方修复源码**，保留原版打包配方、启动脚本、配置和依赖，不直接安装 25.12 的二进制包。
- 同时编译主程序与 ubus 模块；校验 IPK 名称、版本、架构及 AArch64 ELF64。
- 安装前检查精确设备和固件版本、文件哈希、包元数据、opkg 预演和原版回滚包，拒绝任何额外模块或无关软件包变更。
- 各设备独立构建、独立 artifact，内含严格设备配置和只读 `verify.sh` 校验工具。
- 自动备份原包、配置、证书、密钥及服务状态到路由器本地权限为 700 的目录；检测到安装失败时尝试自动回滚。不要把含密钥的备份上传到公开仓库。

**注意：** 这是针对上述两个设备及指定固件的社区构建工具，不代表 ImmortalWrt 官方发布的软件包。官方 SDK 校验索引由 HTTPS 获取，没有单独验证签名；尚未执行长期稳定性测试。AX6000 v1.0.1 已由用户反馈安装和进程检查通过；AX6 仍需真机验证。新程序不是仅应用一个补丁，而是用包含该补丁的完整上游 uhttpd 修复源码重编译。仅处理 uhttpd，不表示其他软件包或内核的漏洞均已修复。

## 来源

- [ImmortalWrt 24.10.7](https://github.com/immortalwrt/immortalwrt/tree/v24.10.7)
- [AX6000 正式版 SDK 下载目录](https://downloads.immortalwrt.org/releases/24.10.7/targets/mediatek/filogic/)
- [AX6 正式版 SDK 下载目录](https://downloads.immortalwrt.org/releases/24.10.7/targets/qualcommax/ipq807x/)
- [上游修复提交](https://github.com/openwrt/uhttpd/commit/93b05e0b65d91c23c5aa8fdde378df1f174ec71d)
- [ImmortalWrt 25.12 分支 uhttpd 配方](https://github.com/immortalwrt/immortalwrt/blob/openwrt-25.12/package/network/services/uhttpd/Makefile)
