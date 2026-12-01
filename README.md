# 黑边裁剪 (BlackBorderCropper)

面向 **iOS 27+** 的原生 SwiftUI 应用，专门用于从相册选取截图，自动检测并裁剪上下黑边（支持跳过顶部状态栏与底部小白条），仅保留实际有效画面并无损保存回相册。

## 核心功能

- **相册截图专属筛选**：默认使用 `PhotosPicker(matching: .screenshots)` 直达相册中的截图，无需申请完整相册读取权限；也可一键切换为“全部照片”以支持从微信、网页等保存的截图。
- **智能黑边识别引擎 (`BlackBorderDetector`)**：
  - 逐行像素扫描，识别纯黑与带视频/JPEG 压缩噪点的近黑边框（默认容差 `18`，可在 `0–60` 间自由调节）。
  - **智能忽略系统栏**：默认开启“忽略顶部状态栏与底部小白条”，当全屏截图顶部有时间/电量/灵动岛、底部有 Home Indicator 位于黑边内时，自动跳过并精准贴合画面边缘。
  - **安全保护**：若整图全黑或无黑边，不会误裁导致图片损坏。
  - **可选左右裁剪**：默认仅裁剪上下黑边，也可在设置中开启“同时裁剪左右黑边”。
- **可视化微调与预览**：
  - 暗色遮罩直观显示待裁掉区域，拖动上下手柄即可逐像素微调并实时查看裁掉的像素数。
  - 一键切换“预览效果 / 继续调整”，并支持一键恢复自动识别或还原原图。
- **批量处理与无损导出**：
  - 一次可选最多 50 张截图，底部缩略图条快速切换与校验，支持单张保存、全部保存以及 `ShareLink` 直接分享。
  - 支持 `PNG（无损）`、`HEIC（高效）`、`JPEG（兼容）` 三种导出格式。

## 环境要求

- **Xcode 27+**（macOS）
- **iOS 27.0+** 真机或模拟器
- **Swift 6.0**

## 方式一：GitHub Actions 云端打包 `.ipa`（无需 Mac，配合自签工具使用）

本项目已内置 `.github/workflows/build-ipa.yml`，使用 GitHub 托管的 `xcode-27` 云端编译并输出无签名 `.ipa`：

1. 在 GitHub 上新建一个仓库（公开仓库完全免费，私有仓库也有每月免费额度）。
2. 在本目录初始化并推送代码到 `main` 分支：
   ```bash
   git init
   git add .
   git commit -m "Initial commit: BlackBorderCropper iOS 27"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库的 **Actions** 页面，等待 **Build Unsigned iOS 27 IPA** 运行完成（约 2–3 分钟；也可以在页面右上角点击 **Run workflow** 手动触发，并可自定义 Bundle ID 或版本号）。
4. 点进该次运行记录，在底部 **Artifacts** 区域下载 `BlackBorderCropper-iOS27-unsigned-ipa`，解压后即可获得 `BlackBorderCropper-iOS27-unsigned.ipa`。
5. 在 Windows / Mac 上使用自签工具（如 **Sideloadly**、**AltStore**、**SideStore**、**爱思助手** 等）导入该 `.ipa` 并自签安装到你的 iPhone。

> 提示：如果推送了版本号标签（例如 `git tag v1.0.0 && git push origin v1.0.0`），工作流还会自动把 `.ipa` 发布到仓库的 **Releases** 页面，直接下载 `.ipa` 无需二次解压。

## 方式二：在 Mac 上用 Xcode 本地运行

1. 将整个 `BlackBorderCropper` 文件夹拷贝到 Mac。
2. 直接双击打开 `BlackBorderCropper.xcodeproj`（或使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 执行 `xcodegen generate` 重新生成工程）。
3. 在 Xcode 中选中 `BlackBorderCropper` Target -> **Signing & Capabilities**，选择你的 Apple Developer Team，并根据需要修改 Bundle Identifier。
4. 选择 iOS 27 模拟器或真机，按 `⌘R` 运行；按 `⌘U` 运行 `BlackBorderCropperTests` 单元测试验证黑边识别算法。
