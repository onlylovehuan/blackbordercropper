import PhotosUI
import SwiftUI

struct EmptyStateView: View {
    @Binding var pickerSelection: [PhotosPickerItem]
    @Binding var screenshotsOnlyFilter: Bool
    let isLoading: Bool

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            // Hero icon card
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.blue.opacity(0.22), .cyan.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 96, height: 96)

                    Image(systemName: "crop")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(.tint)
                }

                VStack(spacing: 8) {
                    Text("自动裁剪截图黑边")
                        .font(.title2.bold())

                    Text("从相册选择一张或多张截图，自动识别并裁掉上下黑边、状态栏与底部小白条，只保留有效画面。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
            }
            .padding(.horizontal, 20)

            // Feature highlights
            VStack(alignment: .leading, spacing: 12) {
                featureRow(
                    icon: "wand.and.stars",
                    title: "智能识别上下黑边",
                    subtitle: "兼容纯黑、视频压缩噪点、顶部状态栏和底部指示条"
                )
                featureRow(
                    icon: "hand.draw",
                    title: "支持手动微调裁切线",
                    subtitle: "拖动上下手柄即可逐像素精确调整保留区域"
                )
                featureRow(
                    icon: "square.stack.3d.up",
                    title: "批量处理 & 无损保存",
                    subtitle: "一次可选最多 50 张截图，保留原始分辨率导出"
                )
            }
            .padding(18)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .padding(.horizontal, 20)

            // Filter picker toggle
            Picker("相册范围", selection: $screenshotsOnlyFilter) {
                Text("仅显示截图").tag(true)
                Text("全部照片").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 36)

            // Primary PhotosPicker button
            PhotosPicker(
                selection: $pickerSelection,
                maxSelectionCount: 50,
                matching: screenshotsOnlyFilter ? .screenshots : .images,
                photoLibrary: .shared()
            ) {
                HStack(spacing: 10) {
                    if isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.headline)
                    }
                    Text(isLoading ? "正在解析截图…" : "选择相册截图")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.accentColor, in: .capsule)
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .padding(.horizontal, 28)

            Spacer()
        }
        .padding(.bottom, 16)
    }

    private func featureRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    EmptyStateView(
        pickerSelection: .constant([]),
        screenshotsOnlyFilter: .constant(true),
        isLoading: false
    )
}
