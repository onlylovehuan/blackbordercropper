# 黑边裁剪 (BlackBorderCropper)

<p align="left">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="BlackBorderCropper/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="BlackBorderCropper/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" />
    <img src="BlackBorderCropper/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="BlackBorderCropper App Icon" width="88" />
  </picture>
</p>

一款面向 **iOS 27+** 的原生 SwiftUI 工具应用，自动检测并裁剪相册截图上下的黑边，只保留有效画面内容，支持批量处理、保存后一键删除原图以及 iOS 快捷指令自动化。

## 核心功能

- **相册截图专属筛选**：默认直达相册中的“截图”分类（无需完整读取权限），也可随时切换为“全部照片”处理微信、网页保存的截图。
- **智能黑边识别引擎 (`BlackBorderDetector`)**：
  - 逐行扫描像素，准确识别纯黑及带视频/JPEG 压缩噪点的暗色边框（容差 `0–60` 可调，默认 `18`）。
  - **智能忽略系统栏**：默认自动跳过黑边内的顶部状态栏、灵动岛与底部 Home Indicator 小白条，精准贴合画面边缘。
  - **可选左右裁剪**：默认专注裁剪上下黑边，亦可在设置中开启同时裁剪左右黑边。
  - **安全防误裁**：无黑边或全黑图片自动保持原尺寸，避免误裁。
- **可视化逐像素微调**：暗色遮罩直观预览待裁区域，拖动上下手柄即可逐像素精确调整，并支持一键切换“预览效果 / 继续调整”。
- **批量处理 & 保存后一键删除原图**：
  - 一次可选最多 50 张截图，支持单张或全部无损导出（`PNG` / `HEIC` / `JPEG`）以及系统分享。
  - 保存完成后支持**一键删除原图 / 一键删除已保存的原图**（也可在设置中开启“保存后自动提示删除原图”），由 iOS 原生弹窗确认并安全移入“最近删除”（30 天内可恢复）。
- **iOS 快捷指令（App Intents）自动化**：内置 **「裁剪截图黑边」** 快捷指令动作，支持后台静默批量去黑边、返回裁剪结果或直接保存到相册，无需打开 App。

## 下载与安装 `.ipa`

本仓库通过 GitHub Actions（`xcode-27` 云端编译）自动构建无签名 `.ipa`：

1. 前往本仓库的 **[Actions](https://github.com/onlylovehuan/blackbordercropper/actions)** 页面，点进最新一次成功的 **Build Unsigned iOS 27 IPA** 构建记录，在底部 **Artifacts** 下载 `BlackBorderCropper-iOS27-unsigned-ipa` 并解压获得 `.ipa`。（如已发布版本，也可直接在 **[Releases](https://github.com/onlylovehuan/blackbordercropper/releases)** 页面直接下载 `.ipa`。）
2. 如需自定义 Bundle ID 或版本号，可在 **Actions -> Build Unsigned iOS 27 IPA** 右上角点击 **Run workflow** 手动触发打包。
3. 使用你常用的自签工具（如 **Sideloadly**、**AltStore**、**SideStore**、**爱思助手** 等）将 `BlackBorderCropper-iOS27-unsigned.ipa` 签名并安装到运行 **iOS 27+** 的 iPhone 上。

## iOS 快捷指令用法

安装 App 后，在系统自带的 **快捷指令** App 中即可搜到 **「裁剪截图黑边」** 动作，可自由组合自动化流程，例如：

- **一键批量清理最近截图**：
  1. `查找照片`（筛选条件：`是截屏`、`最近 N 张`）
  2. `裁剪截图黑边`（开启 `直接保存到相册`，可选调整 `黑边容差`）
  3. （可选）`删除照片` 清理已处理的原截图
- **截屏后快速分享**：从相册或分享菜单直接传入快捷指令，自动裁掉上下黑边后直接发送给微信/备忘录。

## 本地编译与测试

### 环境要求
- **macOS + Xcode 27+**
- **iOS 27.0+**（Swift 6.0）

### 运行方式
1. 克隆仓库并用 Xcode 打开 `BlackBorderCropper.xcodeproj`。
2. 在 `BlackBorderCropper` Target 的 **Signing & Capabilities** 中选择你的开发团队并配置 Bundle Identifier。
3. 按 `⌘R` 运行到 iOS 27 模拟器或真机，按 `⌘U` 运行 `BlackBorderCropperTests` 单元测试。
