import SwiftUI

/// Displays either the interactive crop canvas (original screenshot + draggable handles)
/// or the live cropped result preview.
struct CropEditorView: View {
    let item: ScreenshotItem
    let isPreviewingCropped: Bool
    let previewCroppedImage: UIImage?
    let allowHorizontalHandles: Bool
    let isDeletingOriginals: Bool
    let onUpdateInsets: (NormalizedCropInsets) -> Void
    let onCommitAdjustment: () -> Void
    let onResetAuto: () -> Void
    let onResetOriginal: () -> Void
    let onDeleteOriginal: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Top metric pill
            HStack(spacing: 10) {
                Label("上 -\(item.removedTopPixels)px", systemImage: "arrow.down.to.line")
                Divider().frame(height: 12)
                Label("下 -\(item.removedBottomPixels)px", systemImage: "arrow.up.to.line")
                Divider().frame(height: 12)
                Text(item.outputSizeText)
            }
            .font(.caption.monospacedDigit().weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassEffect(.regular, in: .capsule)

            // Main image canvas
            ZStack {
                if isPreviewingCropped {
                    if let cropped = previewCroppedImage {
                        Image(uiImage: cropped)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                            .transition(.opacity)
                    } else {
                        ProgressView("生成预览中…")
                    }
                } else {
                    Image(uiImage: item.originalImage)
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            CropOverlayView(
                                pixelSize: item.pixelSize,
                                insets: item.activeInsets,
                                allowHorizontalHandles: allowHorizontalHandles,
                                onChange: onUpdateInsets,
                                onCommit: onCommitAdjustment
                            )
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .animation(.easeInOut(duration: 0.2), value: isPreviewingCropped)

            // Quick adjustment & post-save cleanup controls
            HStack(spacing: 10) {
                Button {
                    onResetAuto()
                } label: {
                    Label("自动识别", systemImage: "wand.and.stars")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(!item.isManuallyAdjusted)
                .opacity(item.isManuallyAdjusted ? 1 : 0.45)

                Button {
                    onResetOriginal()
                } label: {
                    Label("还原原图", systemImage: "arrow.uturn.backward")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(!item.activeInsets.hasAnyCrop)
                .opacity(item.activeInsets.hasAnyCrop ? 1 : 0.45)

                if item.isOriginalDeleted {
                    Label("原图已删", systemImage: "trash.slash")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                } else if item.canDeleteOriginal {
                    Button(role: .destructive) {
                        onDeleteOriginal()
                    } label: {
                        Label("删除原图", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .disabled(isDeletingOriginals)
                } else if item.saveState == .saved {
                    Label("已保存", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
            }
        }
    }
}
