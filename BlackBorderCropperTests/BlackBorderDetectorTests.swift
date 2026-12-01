import CoreGraphics
import Testing
@testable import BlackBorderCropper

struct BlackBorderDetectorTests {
    private let detector = BlackBorderDetector()

    @Test("Detects pure black top and bottom borders")
    func detectsPureBlackTopAndBottomBorders() throws {
        let image = try makeTestImage(width: 300, height: 600) { pixel in
            if pixel.y >= 120 && pixel.y < 480 {
                return (60, 140, 230, 255)
            }
            return (0, 0, 0, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == true)
        #expect(result.cropRect == CGRect(x: 0, y: 120, width: 300, height: 360))
        #expect(result.removedTopPixels == 120)
        #expect(result.removedBottomPixels == 120)
    }

    @Test("Detects near-black borders with compression noise")
    func detectsNearBlackCompressionNoiseBorders() throws {
        let image = try makeTestImage(width: 300, height: 600) { pixel in
            if pixel.y >= 100 && pixel.y < 500 {
                return (200, 180, 90, 255)
            }
            // Simulated dark video letterbox compression artifacts (RGB 12)
            return (12, 12, 12, 255)
        }

        let result = detector.detect(in: image, options: CropOptions(blackThreshold: 18))
        #expect(result.detectedBorders == true)
        #expect(result.cropRect == CGRect(x: 0, y: 100, width: 300, height: 400))
    }

    @Test("Skips status bar and Home Indicator inside black letterbox bars")
    func skipsStatusBarAndHomeIndicatorInsideBlackBars() throws {
        let image = try makeTestImage(width: 300, height: 1000) { pixel in
            // Simulated top status bar icons (time on left, battery on right)
            if pixel.y >= 20 && pixel.y < 42 && (pixel.x < 40 || pixel.x >= 265) {
                return (255, 255, 255, 255)
            }
            // Actual picture content
            if pixel.y >= 220 && pixel.y < 780 {
                return (80, 190, 120, 255)
            }
            // Simulated centered Home Indicator pill (~34% width)
            if pixel.y >= 965 && pixel.y < 975 && pixel.x >= 99 && pixel.x < 201 {
                return (240, 240, 240, 255)
            }
            return (0, 0, 0, 255)
        }

        var smartOptions = CropOptions()
        smartOptions.ignoreSystemChrome = true
        let smartResult = detector.detect(in: image, options: smartOptions)
        #expect(smartResult.detectedBorders == true)
        #expect(smartResult.cropRect == CGRect(x: 0, y: 220, width: 300, height: 560))

        var strictOptions = CropOptions()
        strictOptions.ignoreSystemChrome = false
        let strictResult = detector.detect(in: image, options: strictOptions)
        #expect(strictResult.cropRect.origin.y == 20)
        #expect(strictResult.cropRect.maxY == 975)
    }

    @Test("Ignores floating top navigation buttons and page counter inside black bar")
    func ignoresTopNavigationBarAndPageBadgeInsideBlackBorder() throws {
        let image = try makeTestImage(width: 470, height: 1024) { pixel in
            // Status bar (y=26..44)
            if pixel.y >= 26 && pixel.y <= 44 && (pixel.x < 90 || pixel.x > 360) {
                return (245, 245, 245, 255)
            }
            // Back button "<" on left and "找相似" pill on right (y=75..112)
            if pixel.y >= 75 && pixel.y <= 112 && ((pixel.x >= 16 && pixel.x <= 50) || (pixel.x >= 380 && pixel.x <= 455)) {
                return (40, 42, 50, 255)
            }
            // Page indicator "7/7" (y=124..142)
            if pixel.y >= 124 && pixel.y <= 142 && pixel.x >= 425 && pixel.x <= 458 {
                return (180, 180, 180, 255)
            }
            // Main 3:4 photo (y=197..826)
            if pixel.y >= 197 && pixel.y <= 826 {
                return (210, 175, 140, 255)
            }
            return (0, 0, 0, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == true)
        #expect(result.cropRect == CGRect(x: 0, y: 197, width: 470, height: 630))
    }

    @Test("Ignores bottom dashed progress indicator and toolbar buttons inside black bar")
    func ignoresBottomProgressBarAndActionButtonsInsideBlackBorder() throws {
        let image = try makeTestImage(width: 470, height: 1024) { pixel in
            // Status bar
            if pixel.y >= 26 && pixel.y <= 43 && (pixel.x < 90 || pixel.x > 360) {
                return (255, 255, 255, 255)
            }
            // Main photo (y=153..781)
            if pixel.y >= 153 && pixel.y <= 781 {
                return (140, 185, 225, 255)
            }
            // Full-width dashed progress line (y=921..924)
            if pixel.y >= 921 && pixel.y <= 924 && (pixel.x % 20 < 14) {
                return (160, 160, 160, 255)
            }
            // Bottom action buttons (close, camera, play/download) at y=944..990
            if pixel.y >= 944 && pixel.y <= 990 && (pixel.x < 60 || pixel.x > 290) {
                return (45, 45, 50, 255)
            }
            return (0, 0, 0, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == true)
        #expect(result.cropRect == CGRect(x: 0, y: 153, width: 470, height: 629))
    }

    @Test("Preserves two stacked dense photos separated by a dark divider")
    func preservesTwoStackedPhotosWithDarkDivider() throws {
        let image = try makeTestImage(width: 400, height: 1000) { pixel in
            // Top photo (y=100..440, 34% height, 100% dense)
            if pixel.y >= 100 && pixel.y < 440 {
                return (180, 120, 100, 255)
            }
            // Bottom photo (y=480..860, 38% height, 100% dense)
            if pixel.y >= 480 && pixel.y < 860 {
                return (100, 150, 200, 255)
            }
            return (0, 0, 0, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == true)
        #expect(result.cropRect == CGRect(x: 0, y: 100, width: 400, height: 760))
    }

    @Test("Preserves full-bleed image when no black borders exist")
    func preservesFullBleedImage() throws {
        let image = try makeTestImage(width: 300, height: 600) { _ in
            (120, 150, 200, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == false)
        #expect(result.cropRect == CGRect(x: 0, y: 0, width: 300, height: 600))
    }

    @Test("Does not collapse a completely black image")
    func doesNotCollapseAllBlackImage() throws {
        let image = try makeTestImage(width: 300, height: 600) { _ in
            (0, 0, 0, 255)
        }

        let result = detector.detect(in: image, options: CropOptions())
        #expect(result.detectedBorders == false)
        #expect(result.cropRect == CGRect(x: 0, y: 0, width: 300, height: 600))
    }

    @Test("Trims horizontal borders only when enabled")
    func trimsHorizontalBordersOnlyWhenEnabled() throws {
        let image = try makeTestImage(width: 400, height: 400) { pixel in
            if pixel.x >= 50 && pixel.x < 350 && pixel.y >= 60 && pixel.y < 340 {
                return (220, 90, 90, 255)
            }
            return (0, 0, 0, 255)
        }

        var verticalOnly = CropOptions()
        verticalOnly.cropHorizontalBorders = false
        let verticalResult = detector.detect(in: image, options: verticalOnly)
        #expect(verticalResult.cropRect == CGRect(x: 0, y: 60, width: 400, height: 280))

        var allSides = CropOptions()
        allSides.cropHorizontalBorders = true
        let allSidesResult = detector.detect(in: image, options: allSides)
        #expect(allSidesResult.cropRect == CGRect(x: 50, y: 60, width: 300, height: 280))
    }

    // MARK: - Helper

    private func makeTestImage(
        width: Int,
        height: Int,
        pixelProvider: ((x: Int, y: Int)) -> (UInt8, UInt8, UInt8, UInt8)
    ) throws -> CGImage {
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * height)

        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b, a) = pixelProvider((x, y))
                let offset = y * bytesPerRow + x * 4
                buffer[offset] = r
                buffer[offset + 1] = g
                buffer[offset + 2] = b
                buffer[offset + 3] = a
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let cgImage: CGImage? = buffer.withUnsafeMutableBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress,
                  let context = CGContext(
                    data: base,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                  ) else {
                return nil
            }
            return context.makeImage()
        }

        return try #require(cgImage)
    }
}
