# Changelog

## 1.1.0
- 新增正式版 Redmi AX6 stock（qualcommax/ipq807x）独立 SDK 构建。
- 保留 AX6000 支持，GitHub Actions 矩阵分别生成独立 artifact；设备预检拒绝交叉安装。
- 新增只读 verify.sh，检查两个实际文件 SHA256、运行进程和 ubus 模块加载。
- 保留原版依赖预演、备份和回滚；修复包仍为同一官方修复版本，不需要已修复的 AX6000 再次安装。

## 1.0.1
- 兼容原版 Quilt 补丁与 Git diff 文件头，保留逐项比对与祖先检查。
- 增加 Quilt 格式回归测试。

## 1.0.0
- 固定 ImmortalWrt 24.10.7 AX6000 SDK 与基础源码。
- 使用官方 uhttpd 修复提交 93b05e0b，实现针对 GHSA-788h-w5m4-j5xv 的升级。
- 校验旧版 17 个回补补丁全部包含在上游历史且实际增删代码一致。
- GitHub Actions 编译并验证两个 AArch64 IPK。
- 精确固件预检、原软件包备份、安装、自动及手动回滚脚本。
- 仅在 CI 构建与校验通过后上传 artifact；真实设备兼容性需要用户按指引验证。
