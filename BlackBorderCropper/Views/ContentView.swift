import PhotosUI
import SwiftUI

struct ContentView: View {
    @State private var viewModel = CropWorkspaceViewModel()
    @State private var pickerSelection: [PhotosPickerItem] = []
    @State private var isShowingSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                if let selectedItem = viewModel.selectedItem {
                    workspaceContent(selectedItem: selectedItem)
                } else {
                    EmptyStateView(
                        pickerSelection: $pickerSelection,
                        screenshotsOnlyFilter: $viewModel.screenshotsOnlyFilter,
                        isLoading: viewModel.isLoadingPhotos
                    )
                }

                // Floating toast feedback
                if let toast = viewModel.toastMessage {
                    VStack {
                        Text(toast)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .glassEffect(.regular, in: .capsule)
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                            .padding(.top, 8)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .navigationTitle("黑边裁剪")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !viewModel.items.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("清空", role: .destructive) {
                            viewModel.clearAll()
                        }
                    }

                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if let sharePayload = viewModel.sharePayload {
                            ShareLink(
                                item: sharePayload,
                                preview: SharePreview("裁剪后的截图")
                            ) {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }

                        PhotosPicker(
                            selection: $pickerSelection,
                            maxSelectionCount: 50,
                            matching: viewModel.pickerFilter,
                            photoLibrary: .shared()
                        ) {
                            Image(systemName: "photo.badge.plus")
                        }
                        .accessibilityLabel("重新选择截图")

                        Button {
                            isShowingSettings = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .accessibilityLabel("裁剪设置")
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isShowingSettings = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .accessibilityLabel("裁剪设置")
                    }
                }
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsSheetView(
                    options: $viewModel.options,
                    screenshotsOnlyFilter: $viewModel.screenshotsOnlyFilter
                )
            }
            .alert(
                "提示",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("确定", role: .cancel) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .onChange(of: pickerSelection) { _, newSelection in
                guard !newSelection.isEmpty else { return }
                let picked = newSelection
                pickerSelection = []
                Task {
                    await viewModel.loadPickedItems(picked)
                }
            }
            .onChange(of: viewModel.options) { oldValue, newValue in
                let detectionChanged = oldValue.blackThreshold != newValue.blackThreshold
                    || oldValue.noiseTolerance != newValue.noiseTolerance
                    || oldValue.ignoreSystemChrome != newValue.ignoreSystemChrome
                    || oldValue.cropHorizontalBorders != newValue.cropHorizontalBorders
                if detectionChanged {
                    Task {
                        await viewModel.reanalyzeAll()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func workspaceContent(selectedItem: ScreenshotItem) -> some View {
        VStack(spacing: 12) {
            CropEditorView(
                item: selectedItem,
                isPreviewingCropped: viewModel.isPreviewingCropped,
                previewCroppedImage: viewModel.previewCroppedImage,
                allowHorizontalHandles: viewModel.options.cropHorizontalBorders,
                isDeletingOriginals: viewModel.isDeletingOriginals,
                onUpdateInsets: { updated in
                    viewModel.updateActiveInsets(for: selectedItem.id, insets: updated)
                },
                onCommitAdjustment: {
                    viewModel.commitManualAdjustment()
                },
                onResetAuto: {
                    viewModel.resetCurrentToAuto()
                },
                onResetOriginal: {
                    viewModel.resetCurrentToOriginal()
                },
                onDeleteOriginal: {
                    Task {
                        await viewModel.deleteCurrentOriginal()
                    }
                }
            )
            .padding(.top, 4)

            if viewModel.items.count > 1 {
                BatchThumbnailStripView(
                    items: viewModel.items,
                    selectedID: selectedItem.id,
                    onSelect: { id in
                        viewModel.selectItem(id)
                    },
                    onRemove: { id in
                        viewModel.removeItem(id)
                    }
                )
            }

            if viewModel.items.count > 1 && viewModel.deletableSavedOriginalCount > 0 {
                Button(role: .destructive) {
                    Task {
                        await viewModel.deleteAllSavedOriginals()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isDeletingOriginals {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "trash")
                        }
                        Text("一键删除已保存的原图 (\(viewModel.deletableSavedOriginalCount))")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(viewModel.isDeletingOriginals)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            bottomActionBar(selectedItem: selectedItem)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    private func bottomActionBar(selectedItem: ScreenshotItem) -> some View {
        HStack(spacing: 12) {
            // Toggle cropped result preview
            Button {
                viewModel.togglePreviewMode()
            } label: {
                Label(
                    viewModel.isPreviewingCropped ? "继续调整" : "预览效果",
                    systemImage: viewModel.isPreviewingCropped ? "crop" : "eye"
                )
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)

            if viewModel.items.count > 1 {
                // Save current only
                Button {
                    Task {
                        await viewModel.saveCurrent()
                    }
                } label: {
                    Image(systemName: selectedItem.saveState == .saved ? "checkmark" : "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 46, height: 46)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .disabled(selectedItem.saveState == .saving || viewModel.isBatchSaving)
                .accessibilityLabel("仅保存当前截图")

                // Save all button
                Button {
                    Task {
                        await viewModel.saveAll()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.isBatchSaving {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "square.and.arrow.down.on.square")
                        }
                        Text(
                            viewModel.isBatchSaving
                                ? "正在保存…"
                                : "全部保存 (\(viewModel.items.count))"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.accentColor, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isBatchSaving)
            } else {
                // Single photo save button
                Button {
                    Task {
                        await viewModel.saveCurrent()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if selectedItem.saveState == .saving {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(
                                systemName: selectedItem.saveState == .saved
                                    ? "checkmark.circle.fill"
                                    : "square.and.arrow.down"
                            )
                        }
                        Text(selectedItem.saveState == .saved ? "已保存到相册" : "保存到相册")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        selectedItem.saveState == .saved ? Color.green : Color.accentColor,
                        in: .capsule
                    )
                }
                .buttonStyle(.plain)
                .disabled(selectedItem.saveState == .saving)
            }
        }
    }
}

#Preview {
    ContentView()
}
