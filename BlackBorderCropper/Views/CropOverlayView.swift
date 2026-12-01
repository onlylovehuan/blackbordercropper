import SwiftUI

/// Interactive overlay showing dimmed black-border zones and draggable crop lines
/// aligned pixel-accurately to the aspect-fitted screenshot.
struct CropOverlayView: View {
    let pixelSize: CGSize
    let insets: NormalizedCropInsets
    let allowHorizontalHandles: Bool
    let onChange: (NormalizedCropInsets) -> Void
    let onCommit: () -> Void

    @State private var activeHandle: DragHandle?

    private enum DragHandle {
        case top
        case bottom
        case left
        case right
    }

    var body: some View {
        GeometryReader { proxy in
            let frame = fittedImageRect(in: proxy.size)
            let topY = CGFloat(insets.top) * frame.height
            let bottomY = CGFloat(1.0 - insets.bottom) * frame.height
            let leftX = CGFloat(insets.left) * frame.width
            let rightX = CGFloat(1.0 - insets.right) * frame.width
            let contentWidth = max(1, rightX - leftX)
            let contentHeight = max(1, bottomY - topY)

            ZStack(alignment: .topLeading) {
                // Top dimmed crop region
                if topY > 0.5 {
                    Rectangle()
                        .fill(Color.black.opacity(0.62))
                        .frame(width: frame.width, height: topY)
                        .allowsHitTesting(false)
                }

                // Bottom dimmed crop region
                if frame.height - bottomY > 0.5 {
                    Rectangle()
                        .fill(Color.black.opacity(0.62))
                        .frame(width: frame.width, height: max(0, frame.height - bottomY))
                        .offset(y: bottomY)
                        .allowsHitTesting(false)
                }

                // Left dimmed crop region (between top and bottom)
                if leftX > 0.5 {
                    Rectangle()
                        .fill(Color.black.opacity(0.62))
                        .frame(width: leftX, height: contentHeight)
                        .offset(x: 0, y: topY)
                        .allowsHitTesting(false)
                }

                // Right dimmed crop region (between top and bottom)
                if frame.width - rightX > 0.5 {
                    Rectangle()
                        .fill(Color.black.opacity(0.62))
                        .frame(width: max(0, frame.width - rightX), height: contentHeight)
                        .offset(x: rightX, y: topY)
                        .allowsHitTesting(false)
                }

                // Kept-content highlight frame
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: contentWidth, height: contentHeight)
                    .offset(x: leftX, y: topY)
                    .allowsHitTesting(false)

                // Top draggable handle
                horizontalHandleBar(
                    isActive: activeHandle == .top,
                    width: contentWidth
                )
                .position(x: leftX + contentWidth / 2, y: topY)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("cropCanvas"))
                        .onChanged { value in
                            activeHandle = .top
                            let maxTop = 1.0 - insets.bottom - NormalizedCropInsets.minimumContentFraction
                            let rawTop = Double(value.location.y / max(1, frame.height))
                            let clamped = min(max(0, rawTop), max(0, maxTop))
                            var updated = insets
                            updated.top = clamped
                            onChange(updated)
                        }
                        .onEnded { _ in
                            activeHandle = nil
                            onCommit()
                        }
                )

                // Bottom draggable handle
                horizontalHandleBar(
                    isActive: activeHandle == .bottom,
                    width: contentWidth
                )
                .position(x: leftX + contentWidth / 2, y: bottomY)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("cropCanvas"))
                        .onChanged { value in
                            activeHandle = .bottom
                            let maxBottom = 1.0 - insets.top - NormalizedCropInsets.minimumContentFraction
                            let rawBottom = 1.0 - Double(value.location.y / max(1, frame.height))
                            let clamped = min(max(0, rawBottom), max(0, maxBottom))
                            var updated = insets
                            updated.bottom = clamped
                            onChange(updated)
                        }
                        .onEnded { _ in
                            activeHandle = nil
                            onCommit()
                        }
                )

                // Optional left/right handles when horizontal cropping is enabled
                if allowHorizontalHandles {
                    verticalHandleBar(
                        isActive: activeHandle == .left,
                        height: contentHeight
                    )
                    .position(x: leftX, y: topY + contentHeight / 2)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("cropCanvas"))
                            .onChanged { value in
                                activeHandle = .left
                                let maxLeft = 1.0 - insets.right - NormalizedCropInsets.minimumContentFraction
                                let rawLeft = Double(value.location.x / max(1, frame.width))
                                let clamped = min(max(0, rawLeft), max(0, maxLeft))
                                var updated = insets
                                updated.left = clamped
                                onChange(updated)
                            }
                            .onEnded { _ in
                                activeHandle = nil
                                onCommit()
                            }
                    )

                    verticalHandleBar(
                        isActive: activeHandle == .right,
                        height: contentHeight
                    )
                    .position(x: rightX, y: topY + contentHeight / 2)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("cropCanvas"))
                            .onChanged { value in
                                activeHandle = .right
                                let maxRight = 1.0 - insets.left - NormalizedCropInsets.minimumContentFraction
                                let rawRight = 1.0 - Double(value.location.x / max(1, frame.width))
                                let clamped = min(max(0, rawRight), max(0, maxRight))
                                var updated = insets
                                updated.right = clamped
                                onChange(updated)
                            }
                            .onEnded { _ in
                                activeHandle = nil
                                onCommit()
                            }
                    )
                }

                // Floating live pixel readout while dragging
                if let activeHandle {
                    let readout = liveReadoutText(for: activeHandle)
                    Text(readout)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                        .position(
                            x: frame.width / 2,
                            y: activeHandle == .top
                                ? min(frame.height - 24, max(24, topY + 34))
                                : max(24, min(frame.height - 24, bottomY - 34))
                        )
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(.named("cropCanvas"))
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
        }
    }

    private func horizontalHandleBar(isActive: Bool, width: CGFloat) -> some View {
        ZStack {
            // Generous invisible touch area
            Color.clear
                .frame(width: max(60, width), height: 44)

            // Visible grip capsule
            Capsule()
                .fill(isActive ? Color.white : Color.accentColor)
                .overlay(
                    Capsule()
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
                )
                .frame(width: min(64, max(36, width * 0.28)), height: isActive ? 8 : 6)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        }
        .contentShape(Rectangle())
    }

    private func verticalHandleBar(isActive: Bool, height: CGFloat) -> some View {
        ZStack {
            Color.clear
                .frame(width: 44, height: max(60, height))

            Capsule()
                .fill(isActive ? Color.white : Color.accentColor)
                .overlay(
                    Capsule()
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
                )
                .frame(width: isActive ? 8 : 6, height: min(56, max(32, height * 0.22)))
                .shadow(color: .black.opacity(0.35), radius: 3, x: 1)
        }
        .contentShape(Rectangle())
    }

    private func fittedImageRect(in containerSize: CGSize) -> CGRect {
        guard pixelSize.width > 0, pixelSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return CGRect(origin: .zero, size: containerSize)
        }

        let scale = min(
            containerSize.width / pixelSize.width,
            containerSize.height / pixelSize.height
        )
        let fittedWidth = pixelSize.width * scale
        let fittedHeight = pixelSize.height * scale
        let originX = (containerSize.width - fittedWidth) / 2
        let originY = (containerSize.height - fittedHeight) / 2

        return CGRect(x: originX, y: originY, width: fittedWidth, height: fittedHeight)
    }

    private func liveReadoutText(for handle: DragHandle) -> String {
        let rect = insets.pixelRect(for: pixelSize)
        switch handle {
        case .top:
            let topPx = Int(rect.origin.y.rounded())
            return "顶部裁掉 \(topPx) px"
        case .bottom:
            let bottomPx = max(0, Int(pixelSize.height.rounded()) - Int(rect.maxY.rounded()))
            return "底部裁掉 \(bottomPx) px"
        case .left:
            let leftPx = Int(rect.origin.x.rounded())
            return "左侧裁掉 \(leftPx) px"
        case .right:
            let rightPx = max(0, Int(pixelSize.width.rounded()) - Int(rect.maxX.rounded()))
            return "右侧裁掉 \(rightPx) px"
        }
    }
}
