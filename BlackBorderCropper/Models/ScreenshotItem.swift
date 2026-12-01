import Foundation
import UIKit

/// Represents one loaded screenshot in the editing queue.
struct ScreenshotItem: Identifiable, Sendable {
    let id: UUID
    let originalImage: UIImage
    let thumbnail: UIImage
    let pixelSize: CGSize

    /// Auto-detected crop insets from `BlackBorderDetector`.
    var autoInsets: NormalizedCropInsets

    /// Active crop insets (may be manually adjusted by the user).
    var activeInsets: NormalizedCropInsets

    /// Whether the user has manually dragged the crop handles away from the auto-detected value.
    var isManuallyAdjusted: Bool = false

    /// Save status for batch/single export feedback.
    var saveState: SaveState = .idle

    enum SaveState: Equatable, Sendable {
        case idle
        case saving
        case saved
        case failed(String)
    }

    init(
        id: UUID = UUID(),
        originalImage: UIImage,
        thumbnail: UIImage,
        pixelSize: CGSize,
        autoInsets: NormalizedCropInsets
    ) {
        self.id = id
        self.originalImage = originalImage
        self.thumbnail = thumbnail
        self.pixelSize = pixelSize
        self.autoInsets = autoInsets
        self.activeInsets = autoInsets
    }

    var cropRect: CGRect {
        activeInsets.pixelRect(for: pixelSize)
    }

    var removedTopPixels: Int {
        Int(cropRect.origin.y.rounded())
    }

    var removedBottomPixels: Int {
        max(0, Int(pixelSize.height.rounded()) - Int(cropRect.maxY.rounded()))
    }

    var outputSizeText: String {
        let rect = cropRect
        return "\(Int(rect.width)) × \(Int(rect.height))"
    }

    var originalSizeText: String {
        "\(Int(pixelSize.width)) × \(Int(pixelSize.height))"
    }
}
