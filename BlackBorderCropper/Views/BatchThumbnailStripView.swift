import SwiftUI

/// Horizontal thumbnail strip shown when multiple screenshots are loaded for batch cropping.
struct BatchThumbnailStripView: View {
    let items: [ScreenshotItem]
    let selectedID: UUID?
    let onSelect: (UUID) -> Void
    let onRemove: (UUID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { item in
                        let isSelected = item.id == selectedID

                        ZStack(alignment: .topTrailing) {
                            Button {
                                onSelect(item.id)
                            } label: {
                                ZStack(alignment: .bottomTrailing) {
                                    Image(uiImage: item.thumbnail)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 54, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(
                                                    isSelected ? Color.accentColor : Color.secondary.opacity(0.25),
                                                    lineWidth: isSelected ? 2.5 : 1
                                                )
                                        )

                                    statusBadge(for: item)
                                        .padding(4)
                                }
                            }
                            .buttonStyle(.plain)

                            if isSelected {
                                Button {
                                    onRemove(item.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 16))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.75))
                                }
                                .offset(x: 5, y: -5)
                            }
                        }
                        .padding(.top, 5)
                        .padding(.trailing, 5)
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: selectedID) { _, newValue in
                if let newValue {
                    withAnimation(.snappy) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }
        .frame(height: 84)
    }

    @ViewBuilder
    private func statusBadge(for item: ScreenshotItem) -> some View {
        switch item.saveState {
        case .saved:
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .green)
        case .saving:
            ProgressView()
                .controlSize(.mini)
                .tint(.white)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.caption)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
        case .idle:
            if item.isManuallyAdjusted {
                Circle()
                    .fill(.orange)
                    .frame(width: 8, height: 8)
            }
        }
    }
}
