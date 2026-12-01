import CoreGraphics
import Foundation

/// Normalized crop bounds in `[0, 1]` coordinates relative to image width and height,
/// with origin at the top-left corner of the visual image.
struct NormalizedCropInsets: Equatable, Sendable {
    var top: Double
    var bottom: Double
    var left: Double
    var right: Double

    static let zero = NormalizedCropInsets(top: 0, bottom: 0, left: 0, right: 0)

    /// Minimum remaining visible fraction on each axis to prevent collapsing the crop box.
    static let minimumContentFraction: Double = 0.05

    var hasAnyCrop: Bool {
        top > 0.0005 || bottom > 0.0005 || left > 0.0005 || right > 0.0005
    }

    var contentHeightFraction: Double {
        max(0, 1.0 - top - bottom)
    }

    var contentWidthFraction: Double {
        max(0, 1.0 - left - right)
    }

    /// Converts normalized insets into an exact pixel `CGRect` (top-left origin) for `CGImage.cropping(to:)`.
    func pixelRect(for pixelSize: CGSize) -> CGRect {
        let width = Int(pixelSize.width.rounded())
        let height = Int(pixelSize.height.rounded())
        guard width > 0, height > 0 else { return .zero }

        let x = max(0, min(width - 1, Int((left * Double(width)).rounded())))
        let y = max(0, min(height - 1, Int((top * Double(height)).rounded())))
        let rightPx = max(0, min(width - x - 1, Int((right * Double(width)).rounded())))
        let bottomPx = max(0, min(height - y - 1, Int((bottom * Double(height)).rounded())))

        let cropWidth = max(1, width - x - rightPx)
        let cropHeight = max(1, height - y - bottomPx)
        return CGRect(x: x, y: y, width: cropWidth, height: cropHeight)
    }
}

/// Output of running `BlackBorderDetector` on an image.
struct CropDetectionResult: Equatable, Sendable {
    let pixelSize: CGSize
    let cropRect: CGRect
    let normalizedInsets: NormalizedCropInsets
    let detectedBorders: Bool

    var removedTopPixels: Int {
        Int(cropRect.origin.y.rounded())
    }

    var removedBottomPixels: Int {
        max(0, Int(pixelSize.height.rounded()) - Int(cropRect.maxY.rounded()))
    }

    var removedLeftPixels: Int {
        Int(cropRect.origin.x.rounded())
    }

    var removedRightPixels: Int {
        max(0, Int(pixelSize.width.rounded()) - Int(cropRect.maxX.rounded()))
    }

    var outputPixelWidth: Int {
        Int(cropRect.width.rounded())
    }

    var outputPixelHeight: Int {
        Int(cropRect.height.rounded())
    }
}
