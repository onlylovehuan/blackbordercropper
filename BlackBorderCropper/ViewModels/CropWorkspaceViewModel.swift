import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Transferable payload for sharing a cropped screenshot via `ShareLink`.
struct CroppedPhotoTransferable: Transferable, Sendable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            item.data
        }
        .suggestedFileName { item in
            item.filename
        }
    }
}

@MainActor
@Observable
final class CropWorkspaceViewModel {
    var items: [ScreenshotItem] = []
    var selectedItemID: UUID?

    var options = CropOptions()
    var screenshotsOnlyFilter: Bool = true

    var isLoadingPhotos: Bool = false
    var isBatchSaving: Bool = false
    var isDeletingOriginals: Bool = false
    var isPreviewingCropped: Bool = false

    var previewCroppedImage: UIImage?
    var sharePayload: CroppedPhotoTransferable?

    var toastMessage: String?
    var errorMessage: String?

    private let detector = BlackBorderDetector()
    private let cropper = ImageCropper()
    private let saver = PhotoLibrarySaver()

    private var toastDismissTask: Task<Void, Never>?

    var selectedItem: ScreenshotItem? {
        guard let selectedItemID else { return items.first }
        return items.first { $0.id == selectedItemID } ?? items.first
    }

    var selectedIndex: Int? {
        guard let id = selectedItem?.id else { return nil }
        return items.firstIndex { $0.id == id }
    }

    var pickerFilter: PHPickerFilter {
        screenshotsOnlyFilter ? .screenshots : .images
    }

    var savedCount: Int {
        items.filter { $0.saveState == .saved }.count
    }

    var deletableSavedOriginalCount: Int {
        items.filter(\.canDeleteOriginal).count
    }

    // MARK: - Loading from PhotosPicker

    func loadPickedItems(_ pickerItems: [PhotosPickerItem]) async {
        guard !pickerItems.isEmpty else { return }

        isLoadingPhotos = true
        errorMessage = nil
        isPreviewingCropped = false
        previewCroppedImage = nil
        sharePayload = nil

        let currentOptions = options
        let detector = self.detector
        let cropper = self.cropper

        var loadedPairs: [(Int, ScreenshotItem)] = []

        for (index, pickerItem) in pickerItems.enumerated() {
            do {
                let assetID = pickerItem.itemIdentifier
                guard let rawData = try await pickerItem.loadTransferable(type: Data.self) else {
                    continue
                }

                let processed: ScreenshotItem? = await Task.detached(priority: .userInitiated) {
                    guard let decoded = UIImage(data: rawData) else { return nil }
                    let normalized = cropper.normalizeOrientation(decoded)
                    guard let cgImage = normalized.cgImage else { return nil }

                    let detection = detector.detect(in: cgImage, options: currentOptions)
                    let thumb = cropper.makeThumbnail(from: normalized, maxDimension: 220)

                    return ScreenshotItem(
                        assetIdentifier: assetID,
                        originalImage: normalized,
                        thumbnail: thumb,
                        pixelSize: detection.pixelSize,
                        autoInsets: detection.normalizedInsets
                    )
                }.value

                if let processed {
                    loadedPairs.append((index, processed))
                }
            } catch {
                errorMessage = "部分图片加载失败：\(error.localizedDescription)"
            }
        }

        loadedPairs.sort { $0.0 < $1.0 }
        let newItems = loadedPairs.map(\.1)

        if newItems.isEmpty {
            if errorMessage == nil {
                errorMessage = "未能读取所选图片，请重新选择。"
            }
        } else {
            items = newItems
            selectedItemID = newItems.first?.id
            await refreshDerivedPreviewAndShare()

            let croppedCount = newItems.filter { $0.autoInsets.hasAnyCrop }.count
            if newItems.count == 1 {
                showToast(croppedCount > 0 ? "已自动识别黑边" : "未检测到明显黑边，可手动拖动调整")
            } else {
                showToast("已导入 \(newItems.count) 张截图，\(croppedCount) 张检测到黑边")
            }
        }

        isLoadingPhotos = false
    }

    // MARK: - Selection & Cropping Adjustments

    func selectItem(_ id: UUID) {
        selectedItemID = id
        isPreviewingCropped = false
        Task {
            await refreshDerivedPreviewAndShare()
        }
    }

    func removeItem(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: index)

        if items.isEmpty {
            selectedItemID = nil
            previewCroppedImage = nil
            sharePayload = nil
            isPreviewingCropped = false
        } else if selectedItemID == id {
            let nextIndex = min(index, items.count - 1)
            selectedItemID = items[nextIndex].id
            Task {
                await refreshDerivedPreviewAndShare()
            }
        }
    }

    func clearAll() {
        items = []
        selectedItemID = nil
        previewCroppedImage = nil
        sharePayload = nil
        isPreviewingCropped = false
        errorMessage = nil
    }

    func updateActiveInsets(for id: UUID, insets: NormalizedCropInsets) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].activeInsets = insets
        items[idx].isManuallyAdjusted = true
        if items[idx].saveState == .saved {
            items[idx].saveState = .idle
        }
    }

    func commitManualAdjustment() {
        Task {
            await refreshDerivedPreviewAndShare()
        }
    }

    func resetCurrentToAuto() {
        guard let idx = selectedIndex else { return }
        items[idx].activeInsets = items[idx].autoInsets
        items[idx].isManuallyAdjusted = false
        items[idx].saveState = .idle
        showToast("已恢复自动识别区域")
        Task {
            await refreshDerivedPreviewAndShare()
        }
    }

    func resetCurrentToOriginal() {
        guard let idx = selectedIndex else { return }
        items[idx].activeInsets = .zero
        items[idx].isManuallyAdjusted = true
        items[idx].saveState = .idle
        showToast("已重置为原图尺寸")
        Task {
            await refreshDerivedPreviewAndShare()
        }
    }

    /// Re-runs black border detection across all loaded items when options change.
    func reanalyzeAll() async {
        guard !items.isEmpty else { return }

        let currentOptions = options
        let detector = self.detector
        let snapshot: [(UUID, CGImage?)] = items.map { ($0.id, $0.originalImage.cgImage) }

        let updatedMap: [UUID: NormalizedCropInsets] = await Task.detached(priority: .userInitiated) {
            var map: [UUID: NormalizedCropInsets] = [:]
            for (id, cgImage) in snapshot {
                if let cgImage {
                    let result = detector.detect(in: cgImage, options: currentOptions)
                    map[id] = result.normalizedInsets
                }
            }
            return map
        }.value

        for idx in items.indices {
            let id = items[idx].id
            if let detected = updatedMap[id] {
                items[idx].autoInsets = detected
                if !items[idx].isManuallyAdjusted {
                    items[idx].activeInsets = detected
                    if items[idx].saveState == .saved {
                        items[idx].saveState = .idle
                    }
                }
            }
        }

        await refreshDerivedPreviewAndShare()
    }

    // MARK: - Preview & Share Generation

    func togglePreviewMode() {
        isPreviewingCropped.toggle()
        if isPreviewingCropped {
            Task {
                await refreshDerivedPreviewAndShare()
            }
        }
    }

    func refreshDerivedPreviewAndShare() async {
        guard let current = selectedItem else {
            previewCroppedImage = nil
            sharePayload = nil
            return
        }

        let sourceImage = current.originalImage
        let insets = current.activeInsets
        let cropper = self.cropper

        let output: (UIImage?, Data?) = await Task.detached(priority: .userInitiated) {
            guard let cropped = try? cropper.crop(sourceImage, insets: insets) else {
                return (nil, nil)
            }
            let png = cropped.pngData()
            return (cropped, png)
        }.value

        // Guard against stale selection updates.
        guard selectedItem?.id == current.id else { return }

        previewCroppedImage = output.0
        if let pngData = output.1 {
            sharePayload = CroppedPhotoTransferable(
                data: pngData,
                filename: "cropped-screenshot.png"
            )
        } else {
            sharePayload = nil
        }
    }

    // MARK: - Saving to Photos

    func saveCurrent() async {
        guard let idx = selectedIndex else { return }
        await saveItem(at: idx)
        if items.indices.contains(idx), items[idx].saveState == .saved {
            showToast("已保存到系统相册")
            if options.promptDeleteOriginalsAfterSave && items[idx].canDeleteOriginal {
                await deleteCurrentOriginal()
            }
        }
    }

    func saveAll() async {
        guard !items.isEmpty, !isBatchSaving else { return }

        isBatchSaving = true
        errorMessage = nil

        do {
            try await saver.ensureAddPermission()
        } catch {
            errorMessage = error.localizedDescription
            isBatchSaving = false
            return
        }

        var successCount = 0
        var failCount = 0

        for idx in items.indices {
            if items[idx].saveState == .saved {
                successCount += 1
                continue
            }
            await saveItem(at: idx)
            if items.indices.contains(idx), items[idx].saveState == .saved {
                successCount += 1
            } else {
                failCount += 1
            }
        }

        isBatchSaving = false

        if failCount == 0 {
            showToast("已全部保存（\(successCount) 张）到相册")
            if options.promptDeleteOriginalsAfterSave && deletableSavedOriginalCount > 0 {
                await deleteAllSavedOriginals()
            }
        } else {
            errorMessage = "保存完成：成功 \(successCount) 张，失败 \(failCount) 张。"
        }
    }

    // MARK: - Deleting Original Screenshots

    func deleteCurrentOriginal() async {
        guard let item = selectedItem, item.canDeleteOriginal, let assetID = item.assetIdentifier else {
            return
        }
        await deleteOriginals(forItemIDs: [item.id], assetIdentifiers: [assetID])
    }

    func deleteAllSavedOriginals() async {
        let targets = items.filter(\.canDeleteOriginal)
        let itemIDs = targets.map(\.id)
        let assetIDs = targets.compactMap(\.assetIdentifier)
        guard !assetIDs.isEmpty else { return }

        await deleteOriginals(forItemIDs: itemIDs, assetIdentifiers: assetIDs)
    }

    private func deleteOriginals(forItemIDs itemIDs: [UUID], assetIdentifiers: [String]) async {
        guard !isDeletingOriginals else { return }
        isDeletingOriginals = true
        defer { isDeletingOriginals = false }

        do {
            let deletedCount = try await saver.deleteOriginalAssets(identifiers: assetIdentifiers)
            let idSet = Set(itemIDs)
            for idx in items.indices where idSet.contains(items[idx].id) {
                items[idx].isOriginalDeleted = true
            }

            if deletedCount > 0 {
                showToast(deletedCount == 1 ? "原图已移至“最近删除”" : "已将 \(deletedCount) 张原图移至“最近删除”")
            } else {
                showToast("相册中未找到对应原图（可能已被删除）")
            }
        } catch PhotoLibraryError.userCancelled {
            // User cancelled the native iOS deletion confirmation sheet; do nothing.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveItem(at index: Int) async {
        guard items.indices.contains(index) else { return }

        let targetID = items[index].id
        let image = items[index].originalImage
        let insets = items[index].activeInsets
        let exportFormat = options.exportFormat
        let cropper = self.cropper

        items[index].saveState = .saving

        do {
            let encoded: (Data, UTType) = try await Task.detached(priority: .userInitiated) {
                let cropped = try cropper.crop(image, insets: insets)
                return try cropper.encode(cropped, format: exportFormat)
            }.value

            try await saver.saveImageData(encoded.0, utType: encoded.1)

            if let currentIdx = items.firstIndex(where: { $0.id == targetID }) {
                items[currentIdx].saveState = .saved
            }
        } catch {
            if let currentIdx = items.firstIndex(where: { $0.id == targetID }) {
                items[currentIdx].saveState = .failed(error.localizedDescription)
            }
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Toast Helper

    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        withAnimation(.snappy) {
            toastMessage = message
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut) {
                toastMessage = nil
            }
        }
    }
}
