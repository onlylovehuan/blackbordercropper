import CoreGraphics
import Foundation

/// Detects solid and near-black letterbox borders on screenshots, using vertical
/// content segmentation to isolate the primary photo/video frame from floating UI
/// overlays (status bar, navigation buttons, page counters, progress bars, toolbars,
/// and Home Indicator) inside black bars.
struct BlackBorderDetector: Sendable {
    private struct VerticalSegment {
        let start: Int
        let end: Int
        let height: Int
        let heightFraction: Double
        let meanRatio: Double
        let denseRatio: Double
        let score: Double
    }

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

        // Extract contiguous non-black vertical segments.
        let rawSegments = extractSegments(
            isBlackRow: isBlackRow,
            rowNonBlackRatio: rowNonBlackRatio,
            imageHeight: height
        )

        guard let firstSegment = rawSegments.first, let lastSegment = rawSegments.last else {
            // Image is completely black/empty; do not collapse.
            return CropDetectionResult(
                pixelSize: fullSize,
                cropRect: fullRect,
                normalizedInsets: .zero,
                detectedBorders: false
            )
        }

        let top: Int
        let bottom: Int

        if options.ignoreSystemChrome && rawSegments.count > 1 {
            let bounds = isolatePrimaryContentBounds(
                segments: rawSegments,
                imageHeight: height
            )
            top = bounds.top
            bottom = bounds.bottom
        } else {
            top = firstSegment.start
            bottom = lastSegment.end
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

    // MARK: - Vertical Segmentation & Floating UI Chrome Filtering

    private func extractSegments(
        isBlackRow: [Bool],
        rowNonBlackRatio: [Double],
        imageHeight: Int
    ) -> [VerticalSegment] {
        var ranges: [(start: Int, end: Int)] = []
        var y = 0
        while y < imageHeight {
            if isBlackRow[y] {
                y += 1
                continue
            }
            let start = y
            while y < imageHeight && !isBlackRow[y] {
                y += 1
            }
            ranges.append((start: start, end: y - 1))
        }

        guard !ranges.isEmpty else { return [] }

        // Bridge ultra-thin dark scanlines inside a photo (<= 0.4% height) without bridging real UI margins.
        let tinyGapLimit = max(2, Int(Double(imageHeight) * 0.004))
        var mergedRanges: [(start: Int, end: Int)] = []
        for range in ranges {
            if let last = mergedRanges.last, range.start - last.end - 1 <= tinyGapLimit {
                mergedRanges[mergedRanges.count - 1].end = range.end
            } else {
                mergedRanges.append(range)
            }
        }

        return mergedRanges.map { range in
            let segHeight = range.end - range.start + 1
            var ratioSum = 0.0
            var denseRows = 0
            for r in range.start...range.end {
                let ratio = rowNonBlackRatio[r]
                ratioSum += ratio
                if ratio >= 0.70 {
                    denseRows += 1
                }
            }
            let meanRatio = ratioSum / Double(segHeight)
            let denseRatio = Double(denseRows) / Double(segHeight)
            let heightFraction = Double(segHeight) / Double(imageHeight)
            let score = Double(segHeight) * (0.35 + 0.65 * meanRatio)

            return VerticalSegment(
                start: range.start,
                end: range.end,
                height: segHeight,
                heightFraction: heightFraction,
                meanRatio: meanRatio,
                denseRatio: denseRatio,
                score: score
            )
        }
    }

    private func isolatePrimaryContentBounds(
        segments: [VerticalSegment],
        imageHeight: Int
    ) -> (top: Int, bottom: Int) {
        // Pick the dominant dense photo/video region as our anchor.
        var primaryIndex = 0
        for i in 1..<segments.count where segments[i].score > segments[primaryIndex].score {
            primaryIndex = i
        }
        let primary = segments[primaryIndex]

        let minClearGap = max(6, Int(Double(imageHeight) * 0.006))
        let topMarginLimit = Int(Double(imageHeight) * 0.38)
        let bottomMarginStart = Int(Double(imageHeight) * 0.62)

        func isFloatingOverlay(_ seg: VerticalSegment) -> Bool {
            seg.heightFraction <= 0.085
                || (seg.heightFraction <= 0.16 && seg.meanRatio <= 0.65)
                || (seg.denseRatio < 0.25 && seg.heightFraction < primary.heightFraction * 0.45)
        }

        // Expand upward from the primary segment; stop as soon as we hit a floating UI overlay in the top black margin.
        var keepStart = primaryIndex
        if primaryIndex > 0 {
            for i in stride(from: primaryIndex - 1, through: 0, by: -1) {
                let candidate = segments[i]
                let gap = segments[keepStart].start - candidate.end - 1
                let inTopMargin = candidate.end <= topMarginLimit
                if gap >= minClearGap && inTopMargin && isFloatingOverlay(candidate) {
                    break
                }
                keepStart = i
            }
        }

        // Expand downward from the primary segment; stop as soon as we hit a floating UI overlay in the bottom black margin.
        var keepEnd = primaryIndex
        if primaryIndex + 1 < segments.count {
            for i in (primaryIndex + 1)..<segments.count {
                let candidate = segments[i]
                let gap = candidate.start - segments[keepEnd].end - 1
                let inBottomMargin = candidate.start >= bottomMarginStart
                if gap >= minClearGap && inBottomMargin && isFloatingOverlay(candidate) {
                    break
                }
                keepEnd = i
            }
        }

        return (top: segments[keepStart].start, bottom: segments[keepEnd].end)
    }

    // MARK: - Bitmap Rendering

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
