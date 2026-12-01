import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum ImageCropperError: LocalizedError {
    case invalidSourceImage
    case cropFailed
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidSourceImage:
            "无法读取图片像素数据。"
        case .cropFailed:
            "裁剪图片失败，请调整裁剪区域后重试。"
        case .encodingFailed:
            "导出图片数据失败。"
        }
    }
}

/// Handles image orientation normalization, lossless pixel cropping, thumbnails, and export encoding.
struct ImageCropper: Sendable {
    /// Ensures the returned `UIImage` has `.up` orientation with exact 1:1 pixel dimensions.
    func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up, let cgImage = image.cgImage {
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        }

        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let targetSize = CGSize(width: max(1, pixelWidth.rounded()), height: max(1, pixelHeight.rounded()))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Generates a lightweight thumbnail for the batch filmstrip.
    func makeThumbnail(from image: UIImage, maxDimension: CGFloat = 240) -> UIImage {
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        guard width > 0, height > 0 else { return image }

        let scaleFactor = min(1.0, maxDimension / max(width, height))
        let targetSize = CGSize(
            width: max(1, (width * scaleFactor).rounded()),
            height: max(1, (height * scaleFactor).rounded())
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Losslessly crops the source image using normalized insets.
    func crop(_ image: UIImage, insets: NormalizedCropInsets) throws -> UIImage {
        let normalized = normalizeOrientation(image)
        guard let cgImage = normalized.cgImage else {
            throw ImageCropperError.invalidSourceImage
        }

        let pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        let cropRect = insets.pixelRect(for: pixelSize)

        guard let croppedCGImage = cgImage.cropping(to: cropRect) else {
            throw ImageCropperError.cropFailed
        }

        return UIImage(cgImage: croppedCGImage, scale: 1.0, orientation: .up)
    }

    /// Encodes a cropped image into the user-selected file format.
    func encode(_ image: UIImage, format: CropOptions.ExportFormat) throws -> (data: Data, utType: UTType) {
        switch format {
        case .png:
            guard let data = image.pngData() else {
                throw ImageCropperError.encodingFailed
            }
            return (data, .png)

        case .jpeg:
            guard let data = image.jpegData(compressionQuality: 0.95) else {
                throw ImageCropperError.encodingFailed
            }
            return (data, .jpeg)

        case .heic:
            guard let cgImage = image.cgImage else {
                throw ImageCropperError.invalidSourceImage
            }
            let mutableData = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                mutableData,
                UTType.heic.identifier as CFString,
                1,
                nil
            ) else {
                // Fallback to PNG if HEIC encoder is unavailable (e.g., certain simulator runtimes).
                guard let fallback = image.pngData() else {
                    throw ImageCropperError.encodingFailed
                }
                return (fallback, .png)
            }

            let options: [CFString: Any] = [
                kCGImageDestinationLossyCompressionQuality: 0.92
            ]
            CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw ImageCropperError.encodingFailed
            }
            return (mutableData as Data, .heic)
        }
    }
}
