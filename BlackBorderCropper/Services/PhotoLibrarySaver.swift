import Foundation
import Photos
import UniformTypeIdentifiers

enum PhotoLibraryError: LocalizedError {
    case permissionDenied
    case saveFailed(Error)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "没有相册写入权限，请在“设置 > 隐私与安全性 > 照片”中允许添加照片。"
        case .saveFailed(let error):
            "保存到相册失败：\(error.localizedDescription)"
        }
    }
}

/// Saves encoded cropped image data directly to the user's Photos library using `.addOnly` access.
struct PhotoLibrarySaver: Sendable {
    func ensureAddPermission() async throws {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch current {
        case .authorized, .limited:
            return
        case .notDetermined:
            let granted = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard granted == .authorized || granted == .limited else {
                throw PhotoLibraryError.permissionDenied
            }
        default:
            throw PhotoLibraryError.permissionDenied
        }
    }

    func saveImageData(_ data: Data, utType: UTType) async throws {
        try await ensureAddPermission()

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = utType.identifier
                request.addResource(with: .photo, data: data, options: options)
            }
        } catch {
            throw PhotoLibraryError.saveFailed(error)
        }
    }
}
