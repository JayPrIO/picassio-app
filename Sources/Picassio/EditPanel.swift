import PicassioKit
import SwiftUI

struct EditPanel: View {
    static let width: CGFloat = 270
    @Bindable var model: ViewerModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if model.crop != nil { CropControls(model: model) } else { quickFixes }
                    section("Straighten") {
                        slider("Angle", value: model.recipe.straighten, range: -45...45, display: { String(format: "%.1f°", $0) }, set: model.setStraighten)
                    }
                    section("Light") {
                        slider("Exposure", \.exposure, -2...2, display: { String(format: "%+.1f", $0) })
                        slider("Brightness", \.brightness)
                        slider("Contrast", \.contrast)
                        slider("Highlights", \.highlights)
                        slider("Shadows", \.shadows)
                    }
                    section("Color") {
                        slider("Saturation", \.saturation)
                        slider("Warmth", \.temperature)
                        slider("Tint", \.tint)
                    }
                    section("Detail") {
                        slider("Sharpness", \.sharpness, 0...1)
                    }
                }
                .padding(16)
            }
            .disabled(!model.canEdit)
            Divider()
            footer.padding(12)
        }
        .frame(width: Self.width)
        .background(Color(white: 0.13).opacity(0.97), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.12)))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var quickFixes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            tile("Auto Fix", "wand.and.stars", "Improve light and color in one click", action: model.autoFix)
            tile("Crop", "crop", "Crop the photo (C)", action: model.startCrop)
            tile("Reset", "arrow.counterclockwise", "Remove all edits", action: model.resetEdits)
                .disabled(!model.history.hasEdits)
            tile("Rotate", "rotate.right", "Rotate right (⌘R)", action: model.rotateRight)
            tile("Flip ↔", "arrow.left.and.right.righttriangle.left.righttriangle.right", "Mirror left to right", action: model.flipHorizontal)
            tile("Flip ↕", "arrow.up.and.down.righttriangle.up.righttriangle.down", "Flip top to bottom", action: model.flipVertical)
        }
    }

    private func tile(_ title: String, _ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 17)).frame(height: 20)
                Text(title).font(.caption)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle()).help(help)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }

    private func slider(
        _ name: String, _ key: WritableKeyPath<Adjustments, Double>, _ range: ClosedRange<Double> = -1...1,
        display: @escaping (Double) -> String = { "\(Int(($0 * 100).rounded()))" }
    ) -> some View {
        slider(name, value: model.recipe.adjustments[keyPath: key], range: range, display: display) { model.setAdjustment(key, $0) }
    }

    private func slider(
        _ name: String, value: Double, range: ClosedRange<Double>,
        display: (Double) -> String, set: @escaping @MainActor @Sendable (Double) -> Void
    ) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(name)
                Spacer()
                Text(display(value)).monospacedDigit().foregroundStyle(.white.opacity(value == 0 ? 0.45 : 0.9))
            }
            .font(.callout)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { set(0); model.endSliderDrag() }
            .help("Double-click to reset")
            // Passing `set` itself crashes the Swift 6.3 compiler, which Xcode 26 has.
            Slider(value: Binding(get: { value }, set: { set($0) }), in: range) { dragging in
                if !dragging { model.endSliderDrag() }
            }
            .controlSize(.small)
            .accessibilityLabel(name)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(action: model.undo) { Image(systemName: "arrow.uturn.backward").frame(width: 24, height: 24).contentShape(Rectangle()) }
                .disabled(!model.history.canUndo).help("Undo (⌘Z)").accessibilityLabel("Undo")
            Button(action: model.redo) { Image(systemName: "arrow.uturn.forward").frame(width: 24, height: 24).contentShape(Rectangle()) }
                .disabled(!model.history.canRedo).help("Redo (⇧⌘Z)").accessibilityLabel("Redo")
            Spacer()
            Button("Save As…") { Task { await model.saveAs() } }
                .buttonStyle(.bordered).help("Save to a new file (⇧⌘S)")
            Button("Save") { Task { await model.save() } }
                .buttonStyle(.borderedProminent).disabled(!model.canSave).help("Save the edits (⌘S)")
        }
        .buttonStyle(HoverButtonStyle())
        .disabled(!model.canEdit)
    }
}

private struct CropControls: View {
    @Bindable var model: ViewerModel

    private var session: ViewerModel.CropSession { model.crop ?? .init() }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Crop").font(.headline)
                Spacer()
                Text(pixels).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.6))
            }
            HStack {
                Picker("Shape", selection: Binding(get: { session.ratio }, set: { model.setCropRatio($0, swapped: session.swapped) })) {
                    ForEach(CropRatio.allCases) { Text($0.rawValue).tag($0) }
                }
                Button { model.setCropRatio(session.ratio, swapped: !session.swapped) } label: {
                    Image(systemName: "rectangle.portrait.rotate")
                }
                .disabled(session.ratio == .free || session.ratio == .square)
                .help("Switch between wide and tall").accessibilityLabel("Switch between wide and tall")
            }
            HStack {
                Button("Cancel", action: model.cancelCrop).help("Keep the photo as it was (Esc)")
                Button("Apply Crop", action: model.applyCrop).buttonStyle(.borderedProminent).help("Crop to the frame (Return)")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var pixels: String {
        let size = model.cropCanvasSize
        return "\(Int((session.rect.width * size.width).rounded())) × \(Int((session.rect.height * size.height).rounded()))"
    }
}
