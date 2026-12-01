import Foundation

/// Configuration options for automatic black-border detection, export, and cleanup.
struct CropOptions: Equatable, Sendable {
    /// Maximum RGB channel value (0...60) considered "near-black".
    /// Default 18 handles pure OLED black as well as slight video/JPEG compression noise.
    var blackThreshold: Int = 18

    /// Fraction of non-black pixels allowed in a row before treating it as real content (0.0...0.08).
    /// Default 0.015 (1.5%) tolerates thin scroll indicators or rounded corner artifacts.
    var noiseTolerance: Double = 0.015

    /// Skip the iOS status bar at the top and the Home Indicator pill at the bottom
    /// when they sit inside a solid black letterbox bar.
    var ignoreSystemChrome: Bool = true

    /// Optionally also trim left and right black borders.
    /// Off by default to focus strictly on top and bottom borders.
    var cropHorizontalBorders: Bool = false

    /// Export format when saving cropped images to Photos.
    var exportFormat: ExportFormat = .png

    /// Automatically prompt the iOS deletion dialog for original screenshots right after saving.
    var promptDeleteOriginalsAfterSave: Bool = false

    enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
        case png = "PNG"
        case heic = "HEIC"
        case jpeg = "JPEG"

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .png: "PNG（无损）"
            case .heic: "HEIC（高效）"
            case .jpeg: "JPEG（兼容）"
            }
        }
    }
}
