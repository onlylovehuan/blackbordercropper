import AppIntents
import Foundation
import UIKit
import UniformTypeIdentifiers

/// App Intent for iOS Shortcuts: batch-detect and crop top/bottom black borders from screenshots.
struct CropBlackBordersIntent: AppIntent {
    static let title: LocalizedStringResource = "裁剪截图黑边"
    static let description = IntentDescription(
        "自动检测并批量裁剪图片上下的黑边，只保留实际画面内容，可直接在快捷指令中链式处理或保存到相册。",
        categoryName: "图片处理"
    )
    static let openAppWhenRun: Bool = false

    @Parameter(
        title: "截图图片",
        description: "选择一张或多张需要去除黑边的截图",
        supportedContentTypes: [.image]
    )
    var images: [IntentFile]

    @Parameter(
        title: "黑边容差",
        description: "数值越大，越深灰的暗色边框也会被识别为黑边（0–60）",
        default: 18,
        inclusiveRange: (0, 60)
    )
    var blackThreshold: Int

    @Parameter(
        title: "过滤黑边内按钮与状态栏",
        description: "自动定位主画面并跳过黑边内的状态栏、返回/找相似按钮、页码、进度条、底部工具栏及小白条",
        default: true
    )
    var ignoreSystemChrome: Bool

    @Parameter(
        title: "同时裁剪左右黑边",
        default: false
    )
    var cropHorizontalBorders: Bool

    @Parameter(
        title: "直接保存到相册",
        description: "开启后会自动把裁剪结果保存到系统相册",
        default: false
    )
    var saveToPhotos: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("裁剪 \(\.$images) 的黑边") {
            \.$blackThreshold
            \.$ignoreSystemChrome
            \.$cropHorizontalBorders
            \.$saveToPhotos
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> & ProvidesDialog {
        guard !images.isEmpty else {
            return .result(value: [], dialog: "未收到任何图片。")
        }

        let options = CropOptions(
            blackThreshold: min(max(0, blackThreshold), 60),
            ignoreSystemChrome: ignoreSystemChrome,
            cropHorizontalBorders: cropHorizontalBorders,
            exportFormat: .png
        )

        let detector = BlackBorderDetector()
        let cropper = ImageCropper()
        let saver = PhotoLibrarySaver()

        if saveToPhotos {
            try await saver.ensureAddPermission()
        }

        var outputFiles: [IntentFile] = []
        var croppedCount = 0

        for (index, file) in images.enumerated() {
            guard let sourceImage = UIImage(data: file.data) else {
                continue
            }

            let normalized = cropper.normalizeOrientation(sourceImage)
            guard let cgImage = normalized.cgImage else {
                continue
            }

            let detection = detector.detect(in: cgImage, options: options)
            if detection.detectedBorders {
                croppedCount += 1
            }

            let croppedImage = try cropper.crop(normalized, insets: detection.normalizedInsets)
            let encoded = try cropper.encode(croppedImage, format: .png)

            if saveToPhotos {
                try await saver.saveImageData(encoded.data, utType: encoded.utType)
            }

            let baseName = URL(fileURLWithPath: file.filename)
                .deletingPathExtension()
                .lastPathComponent
            let cleanBase = baseName.isEmpty ? "screenshot_\(index + 1)" : baseName
            let outputFilename = "\(cleanBase)_cropped.png"

            outputFiles.append(
                IntentFile(
                    data: encoded.data,
                    filename: outputFilename,
                    type: encoded.utType
                )
            )
        }

        let total = outputFiles.count
        if saveToPhotos {
            return .result(
                value: outputFiles,
                dialog: "已处理并保存 \(total) 张图片，其中 \(croppedCount) 张裁掉了黑边。"
            )
        } else {
            return .result(
                value: outputFiles,
                dialog: "已处理 \(total) 张图片，其中 \(croppedCount) 张裁掉了黑边。"
            )
        }
    }
}

/// Exposes ready-to-use Shortcuts in the iOS Shortcuts app and Spotlight.
struct BlackBorderShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .blue

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CropBlackBordersIntent(),
            phrases: [
                "用 \(.applicationName) 裁剪截图黑边",
                "使用 \(.applicationName) 批量去黑边"
            ],
            shortTitle: "裁剪截图黑边",
            systemImageName: "crop"
        )
    }
}
