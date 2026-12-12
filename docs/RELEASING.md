# YSnip 发版

YSnip 使用临时签名（ad-hoc），无需开发者证书、Apple 公证凭据或本机固定证书。构建会校验签名，安装脚本和 Homebrew Cask 不会自动移除系统隔离标记。

## 通过 GitHub Actions 发布

1. 确认 `main` 的 `VERSION` 是要发布的三段版本号，对应的 `v<版本号>` 标签已推送。比如 `v1.3.0` 已存在时直接使用它，不要重新打标签。
2. 打开 [Actions → Release](https://github.com/izz520/YSnip/actions/workflows/release.yml)。如果仓库尚未启用 Actions，先在 Actions 页启用。
3. 点击 **Run workflow**，选择 **main**，再点 **Run workflow**。工作流从 main 读取版本号，从对应标签取源码。它会运行测试，分别构建 Apple 芯片和 Intel 版本，校验签名、版本和架构，然后直接发布含两个 ZIP 的 GitHub 正式版。
4. 在 [Releases](https://github.com/izz520/YSnip/releases) 核对两个附件。工作流使用 GitHub 自带的临时令牌，无需在本机授权 GitHub CLI。如果仓库不允许自动创建 PR，请从 `cask/v<版本号>` 分支手动创建并合并 Cask PR。

仅推送标签不会触发发布。已有同版本正式版或草稿时工作流停止，先检查发布页，避免覆盖用户已经下载的文件。发布后如果只是 Cask 更新失败，可以单独执行下方最后一步。

## 本机手动发布

1. 在目标版本的同一提交上依次运行 `bash scripts/bundle.sh --arch arm64` 和 `bash scripts/bundle.sh --arch x86_64`。每次打包都会清空 `dist`，请先保存前一个 ZIP。
2. 在本仓库为该提交的标签创建正式 Release，上传 `YSnip-v<版本号>-macOS-arm64.zip` 和 `YSnip-v<版本号>-macOS-x86_64.zip`。保持原文件名。
3. 运行 `bash scripts/update-cask.sh` 下载正式发布的两个包并生成 `Casks/ysnip.rb`，检查后提交。重新构建的 ZIP 校验值可能不同，不能代替线上原包。

## 升级说明

应用标识为 `com.yasol.ysnip`。从 `top.xy.msnip` 首次切换时，请先退出旧版并手动安装一次。配置目录保持不变，macOS 可能要求重新授权。应用内更新只读取 `izz520/YSnip` 的较新正式版。
