import CoreGraphics
import Foundation

/// Detects solid and near-black letterbox borders on screenshots.
struct BlackBorderDetector: Sendable {
    /// Analyzes a `.up`-oriented `CGImage` and returns the detected content bounds.
    func detect(in cgImage: CGImage, options: CropOptions = CropOptions()) -> CropDetectionResult {
        let width = cgImage.width
        let height = cgImage.height
        let fullSize = CGSize(width: width, height: height)
        let fullRect = CGRect(origin: .zero, size: fullSize)

        guard width >= 4, height >= 4 else {
            return CropDetectionResult(
                pixelSize: fullSize,
                cropRect: fullRect,
                normalizedInsets: .zero,
                detectedBorders: false
            )
        }

        guard let rgba = renderRGBA(cgImage: cgImage, width: width, height: height) else {
            return CropDetectionResult(
                pixelSize: fullSize,
                cropRect: fullRect,
                normalizedInsets: .zero,
                detectedBorders: false
            )
        }

        let threshold = UInt8(clamping: options.blackThreshold)
        let noiseTolerance = max(0.0, min(0.25, options.noiseTolerance))
        let xStep = width > 1200 ? 2 : 1

        var rowNonBlackRatio = [Double](repeating: 0, count: height)
        var isBlackRow = [Bool](repeating: true, count: height)

        rgba.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            let rowStride = width * 4

            for y in 0..<height {
                let rowOffset = y * rowStride
                var sampled = 0
                var nonBlack = 0
                var x = 0
                while x < width {
                    let px = rowOffset + x * 4
                    let r = base[px]
                    let g = base[px + 1]
                    let b = base[px + 2]
                    let a = base[px + 3]

                    // Transparent pixels count as empty/border.
                    if a > 0 && (r > threshold || g > threshold || b > threshold) {
                        nonBlack += 1
                    }
                    sampled += 1
                    x += xStep
                }

                let ratio = sampled > 0 ? Double(nonBlack) / Double(sampled) : 0
                rowNonBlackRatio[y] = ratio
                isBlackRow[y] = ratio <= noiseTolerance
            }
        }

        guard var top = isBlackRow.firstIndex(of: false),
              var bottom = isBlackRow.lastIndex(of: false),
              top < bottom else {
            // Image is completely black/empty; do not collapse.
            return CropDetectionResult(
                pixelSize: fullSize,
                cropRect: fullRect,
                normalizedInsets: .zero,
                detectedBorders: false
            )
        }

        if options.ignoreSystemChrome {
            let minBlackBand = max(8, Int(Double(height) * 0.02))

            // 1. Skip iOS status bar / Dynamic Island when sitting inside a black top bar.
            let statusBarMaxY = Int(Double(height) * 0.08)
            let topSearchLimit = min(height, Int(Double(height) * 0.14))
            if top < statusBarMaxY {
                var y = top
                while y < topSearchLimit {
                    if isBlackRow[y] {
                        var bandEnd = y
                        while bandEnd < height && isBlackRow[bandEnd] {
                            bandEnd += 1
                        }
                        if bandEnd - y >= minBlackBand {
                            top = bandEnd
                            break
                        }
                        y = bandEnd
                    } else {
                        if rowNonBlackRatio[y] > 0.35 || y >= statusBarMaxY {
                            break
                        }
                        y += 1
                    }
                }
            }

            // 2. Skip iOS Home Indicator pill when sitting inside a black bottom bar.
            let homeZoneMinY = height - Int(Double(height) * 0.055)
            let bottomSearchMinY = max(0, height - Int(Double(height) * 0.11))
            if bottom >= homeZoneMinY {
                var y = bottom
                while y >= bottomSearchMinY {
                    if isBlackRow[y] {
                        var bandStart = y
                        while bandStart >= 0 && isBlackRow[bandStart] {
                            bandStart -= 1
                        }
                        if y - bandStart >= minBlackBand {
                            bottom = bandStart
                            break
                        }
                        y = bandStart
                    } else {
                        if rowNonBlackRatio[y] > 0.48 || y < homeZoneMinY {
                            break
                        }
                        y -= 1
                    }
                }
            }
        }

        // Guard against over-cropping or collapsing content.
        let contentHeight = bottom - top + 1
        let minContentHeight = max(2, Int(Double(height) * NormalizedCropInsets.minimumContentFraction))
        guard top < bottom, contentHeight >= minContentHeight else {
            return CropDetectionResult(
                pixelSize: fullSize,
                cropRect: fullRect,
                normalizedInsets: .zero,
                detectedBorders: false
            )
        }

        // Optional horizontal border trimming inside the detected vertical band.
        var left = 0
        var right = width - 1

        if options.cropHorizontalBorders {
            let yStep = contentHeight > 1200 ? 2 : 1
            var isBlackColumn = [Bool](repeating: true, count: width)

            rgba.withUnsafeBufferPointer { buffer in
                guard let base = buffer.baseAddress else { return }
                let rowStride = width * 4

                for x in 0..<width {
                    var sampled = 0
                    var nonBlack = 0
                    var y = top
                    while y <= bottom {
                        let px = y * rowStride + x * 4
                        let r = base[px]
                        let g = base[px + 1]
                        let b = base[px + 2]
                        let a = base[px + 3]

                        if a > 0 && (r > threshold || g > threshold || b > threshold) {
                            nonBlack += 1
                        }
                        sampled += 1
                        y += yStep
                    }

                    let ratio = sampled > 0 ? Double(nonBlack) / Double(sampled) : 0
                    isBlackColumn[x] = ratio <= noiseTolerance
                }
            }

            if let detectedLeft = isBlackColumn.firstIndex(of: false),
               let detectedRight = isBlackColumn.lastIndex(of: false),
               detectedLeft < detectedRight {
                let contentWidth = detectedRight - detectedLeft + 1
                let minContentWidth = max(2, Int(Double(width) * NormalizedCropInsets.minimumContentFraction))
                if contentWidth >= minContentWidth {
                    left = detectedLeft
                    right = detectedRight
                }
            }
        }

        let cropRect = CGRect(
            x: left,
            y: top,
            width: right - left + 1,
            height: bottom - top + 1
        )

        let insets = NormalizedCropInsets(
            top: Double(top) / Double(height),
            bottom: Double(height - 1 - bottom) / Double(height),
            left: Double(left) / Double(width),
            right: Double(width - 1 - right) / Double(width)
        )

        let detected = top > 0 || bottom < height - 1 || left > 0 || right < width - 1

        return CropDetectionResult(
            pixelSize: fullSize,
            cropRect: cropRect,
            normalizedInsets: insets,
            detectedBorders: detected
        )
    }

    private func renderRGBA(cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let rendered: Bool = buffer.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                  ) else {
                return false
            }

            context.interpolationQuality = .none
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        return rendered ? buffer : nil
    }
}
