import SwiftUI

struct SettingsSheetView: View {
    @Binding var options: CropOptions
    @Binding var screenshotsOnlyFilter: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("黑边颜色容差")
                            Spacer()
                            Text("\(options.blackThreshold)")
                                .font(.body.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.tint)
                        }

                        Slider(
                            value: Binding(
                                get: { Double(options.blackThreshold) },
                                set: { options.blackThreshold = Int($0.rounded()) }
                            ),
                            in: 0...60,
                            step: 1
                        )

                        HStack(spacing: 8) {
                            presetChip(title: "纯黑 (6)", value: 6)
                            presetChip(title: "标准 (18)", value: 18)
                            presetChip(title: "深灰 (35)", value: 35)
                        }
                    }
                    .padding(.vertical, 4)

                    Toggle("智能过滤黑边内按钮与状态栏", isOn: $options.ignoreSystemChrome)

                    Toggle("同时裁剪左右黑边", isOn: $options.cropHorizontalBorders)
                } header: {
                    Text("自动检测设置")
                } footer: {
                    Text("数值越大，越深灰的暗色边框也会被识别为黑边。开启“智能过滤黑边内按钮与状态栏”会自动识别主画面并跳过黑边区域里的顶部状态栏、返回/找相似按钮、页码、进度条、底部操作栏及小白条。")
                }

                Section {
                    Picker("导出格式", selection: $options.exportFormat) {
                        ForEach(CropOptions.ExportFormat.allCases) { format in
                            Text(format.displayName).tag(format)
                        }
                    }

                    Toggle("保存后自动提示删除原图", isOn: $options.promptDeleteOriginalsAfterSave)

                    Toggle("相册选择器仅显示截图", isOn: $screenshotsOnlyFilter)
                } header: {
                    Text("相册与导出")
                } footer: {
                    Text("删除原图前会弹出系统确认框，已删除的原图会移入相册“最近删除”并保留 30 天。如果图片是从微信、网页保存下来的截图，可关闭“仅显示截图”以便从全部相册选取。")
                }
            }
            .navigationTitle("裁剪设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func presetChip(title: String, value: Int) -> some View {
        let selected = options.blackThreshold == value
        return Button(title) {
            options.blackThreshold = value
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12),
            in: .capsule
        )
        .foregroundStyle(selected ? Color.accentColor : Color.primary)
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsSheetView(
        options: .constant(CropOptions()),
        screenshotsOnlyFilter: .constant(true)
    )
}
