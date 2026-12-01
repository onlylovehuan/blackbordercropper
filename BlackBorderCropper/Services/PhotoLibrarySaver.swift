import Foundation
import Photos
import UniformTypeIdentifiers

enum PhotoLibraryError: LocalizedError {
    case addPermissionDenied
    case readWritePermissionDenied
    case userCancelled
    case saveFailed(Error)
    case deleteFailed(Error)

    var errorDescription: String? {
        switch self {
        case .addPermissionDenied:
            "没有相册写入权限，请在“设置 > 隐私与安全性 > 照片”中允许添加照片。"
        case .readWritePermissionDenied:
            "删除原图需要完整的照片访问权限，请在“设置 > 隐私与安全性 > 照片”中开启完全访问。"
        case .userCancelled:
            nil
        case .saveFailed(let error):
            "保存到相册失败：\(error.localizedDescription)"
        case .deleteFailed(let error):
            "删除原图失败：\(error.localizedDescription)"
        }
    }
}

/// Saves encoded cropped images and optionally deletes original screenshots from Photos.
struct PhotoLibrarySaver: Sendable {
    func ensureAddPermission() async throws {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch current {
        case .authorized, .limited:
            return
        case .notDetermined:
            let granted = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard granted == .authorized || granted == .limited else {
                throw PhotoLibraryError.addPermissionDenied
            }
        default:
            throw PhotoLibraryError.addPermissionDenied
        }
    }

    func ensureReadWritePermission() async throws {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch current {
        case .authorized, .limited:
            return
        case .notDetermined:
            let granted = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard granted == .authorized || granted == .limited else {
                throw PhotoLibraryError.readWritePermissionDenied
            }
        default:
            throw PhotoLibraryError.readWritePermissionDenied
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

    /// Requests iOS to move the specified original `PHAsset`s to "Recently Deleted".
    /// iOS displays a native confirmation alert before deleting.
    @discardableResult
    func deleteOriginalAssets(identifiers: [String]) async throws -> Int {
        let uniqueIDs = Array(Set(identifiers))
        guard !uniqueIDs.isEmpty else { return 0 }

        try await ensureReadWritePermission()

        let assets = PHAsset.fetchAssets(withLocalIdentifiers: uniqueIDs, options: nil)
        let count = assets.count
        guard count > 0 else { return 0 }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
            return count
        } catch let nsError as NSError where nsError.domain == PHPhotosErrorDomain && nsError.code == PHPhotosError.userCancelled.rawValue {
            throw PhotoLibraryError.userCancelled
        } catch {
            throw PhotoLibraryError.deleteFailed(error)
        }
    }
}
