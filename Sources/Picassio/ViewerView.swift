import PicassioKit
import SwiftUI

/// Everything in the overlay window: the photo with the controls around it.
struct ViewerView: View {
    @Bindable var model: ViewerModel

    var body: some View {
        ZStack {
            CanvasHost(canvas: model.canvas)
            status
            if model.controlsVisible {
                controls.transition(.opacity)
            }
            if let job = model.export {
                Color.black.opacity(0.35).contentShape(Rectangle()).onTapGesture {}
                ExportPanel(model: model, job: job)
            }
            if let toast = model.toast {
                VStack {
                    Text(toast)
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(.black.opacity(0.75), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
                        .padding(.top, 60)
                    Spacer()
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.controlsVisible)
        .animation(.easeInOut(duration: 0.2), value: model.isEditing)
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .foregroundStyle(.white)
        .ignoresSafeArea()
        .onChange(of: model.caption, initial: true) { _, caption in model.window?.show(caption) }
    }

    @ViewBuilder private var status: some View {
        switch model.stage {
        case .loading: if model.isSlow { ProgressView().controlSize(.large).allowsHitTesting(false) }
        case .failed(let message):
            VStack(spacing: 10) {
                Image(systemName: "photo.badge.exclamationmark").font(.system(size: 44))
                Text(message)
            }
            .foregroundStyle(.white.opacity(0.75))
            .allowsHitTesting(false)
        case .empty, .ready: EmptyView()
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if model.windowMode == .fullScreen {
                    TitleBar(model: model)
                } else if model.accessDenied {
                    AccessNotice().padding(.top, 12)
                }
                HStack {
                    arrow("chevron.left", "Previous photo (←)", action: model.previous)
                    Spacer()
                    arrow("chevron.right", "Next photo (→)", action: model.next)
                }
                .frame(maxHeight: .infinity)
                VStack(spacing: 10) {
                    if !model.isPlaying { Filmstrip(model: model) }
                    ControlBar(model: model).onHover { model.pointer(onControls: $0) }
                }
                .padding(.bottom, 14)
            }
            if model.isEditing {
                EditPanel(model: model)
                    .padding(.vertical, 12).padding(.trailing, 12)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder private func arrow(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        if model.photos.count > 1, model.crop == nil {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 52, height: 88)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle())
            .padding(.horizontal, 12)
            .help(help)
            .accessibilityLabel(help)
        }
    }
}

private struct CanvasHost: NSViewRepresentable {
    let canvas: PhotoCanvas
    func makeNSView(context: Context) -> PhotoCanvas { canvas }
    func updateNSView(_ view: PhotoCanvas, context: Context) {}
}

/// Dim until the pointer is over it.
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Hovering(configuration: configuration) }

    private struct Hovering: View {
        let configuration: Configuration
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            configuration.label
                .opacity(opacity)
                .onHover { hovering = $0 }
        }

        private var opacity: Double {
            if !isEnabled { return 0.3 }
            if configuration.isPressed { return 0.6 }
            return hovering ? 1 : 0.8
        }
    }
}

private struct TitleBar: View {
    let model: ViewerModel

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                if let url = model.current {
                    if model.hasUnsavedEdits(url) {
                        Circle().fill(.orange).frame(width: 8, height: 8).accessibilityLabel("Unsaved edits")
                    }
                    Text(url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if model.photos.count > 1 {
                        Text("\(model.index + 1) of \(model.photos.count)").foregroundStyle(.white.opacity(0.6)).monospacedDigit()
                    } else if model.accessDenied {
                        AccessNotice()
                    }
                }
            }
            .padding(.horizontal, 60)
            HStack {
                Spacer()
                Button { model.close() } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(HoverButtonStyle())
                .help("Close (Esc)")
                .accessibilityLabel("Close")
                .padding(.trailing, 10)
            }
        }
        .frame(height: 48)
        // Stays readable over a photo during a slideshow.
        .shadow(color: .black.opacity(0.8), radius: 3)
    }
}

private struct AccessNotice: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("Picassio can’t see the other photos in this folder.").foregroundStyle(.white.opacity(0.6))
            Button("Allow Access…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
            }
            .controlSize(.small)
        }
    }
}

struct Filmstrip: View {
    let model: ViewerModel

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(Array(model.photos.enumerated()), id: \.element) { index, url in
                        Thumbnail(url: url, loader: model.loader, isCurrent: index == model.index, isUnsaved: model.hasUnsavedEdits(url), version: model.versions[url] ?? 0)
                            .onTapGesture { model.select(index) }
                            .accessibilityAddTraits(index == model.index ? [.isButton, .isSelected] : .isButton)
                            .id(url)
                    }
                }
                .padding(.horizontal, 12)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .frame(height: 64)
            .onChange(of: model.current, initial: true) { _, url in
                withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(url, anchor: .center) }
            }
            .onChange(of: model.photos) { _, _ in scroll.scrollTo(model.current, anchor: .center) }
        }
    }
}

private struct Thumbnail: View {
    let url: URL
    let loader: ImageLoader
    let isCurrent: Bool
    let isUnsaved: Bool
    let version: Int
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.white.opacity(0.08)
            if let image {
                Image(decorative: image, scale: 2).resizable().scaledToFill()
            } else if failed {
                Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.white.opacity(0.4))
            }
        }
        .frame(width: 76, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .opacity(isCurrent ? 1 : 0.6)
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white, lineWidth: isCurrent ? 2.5 : 0))
        .overlay(alignment: .topTrailing) {
            if isUnsaved { Circle().fill(.orange).stroke(.black.opacity(0.75), lineWidth: 2).frame(width: 9, height: 9).padding(5) }
        }
        .contentShape(Rectangle())
        .help(url.lastPathComponent)
        .accessibilityLabel(url.lastPathComponent + (isUnsaved ? ", unsaved edits" : ""))
        .task(id: version) {
            let loaded = await loader.thumbnail(url)
            guard !Task.isCancelled else { return }
            image = loaded
            failed = loaded == nil
        }
    }
}

struct ControlBar: View {
    @Bindable var model: ViewerModel

    /// A narrow window leaves out what the keyboard, mouse and menus also do.
    private enum Size { case full, medium, small }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(.full)
            bar(.medium)
            bar(.small)
        }
    }

    private func bar(_ size: Size) -> some View {
        HStack(spacing: 18) {
            if size != .small { zoom(slider: size == .full) }
            playback(interval: size != .small)
            tools
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .background(.black.opacity(0.55), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .fixedSize()
    }

    private func zoom(slider: Bool) -> some View {
        HStack(spacing: 8) {
            button("minus.magnifyingglass", "Zoom out (−)") { model.canvas.zoom(by: 0.8) }
            if slider {
                Slider(value: Binding(get: { model.zoom.position }, set: { model.canvas.zoom(toPosition: $0) }))
                    .frame(width: 110).controlSize(.small).accessibilityLabel("Zoom")
            }
            button("plus.magnifyingglass", "Zoom in (+)") { model.canvas.zoom(by: 1.25) }
            if slider {
                Button { model.canvas.zoomToFit() } label: {
                    Text("\(model.zoom.percent)%").monospacedDigit().frame(width: 46, alignment: .leading)
                }
                .buttonStyle(HoverButtonStyle()).help("Fit to screen (0)")
            }
        }
        .disabled(model.stage != .ready || model.crop != nil)
    }

    private func playback(interval: Bool) -> some View {
        HStack(spacing: 14) {
            button("backward.end.fill", "Previous photo (←)", action: model.previous)
                .disabled(!model.canPlay || model.crop != nil)
            Button(action: model.togglePlaying) {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor, in: Circle())
            }
            .buttonStyle(HoverButtonStyle())
            .disabled(!model.canPlay || model.crop != nil)
            .help(model.isPlaying ? "Pause slideshow (Space)" : "Play slideshow from here (Space)")
            .accessibilityLabel(model.isPlaying ? "Pause slideshow" : "Play slideshow")
            button("forward.end.fill", "Next photo (→)", action: model.next)
                .disabled(!model.canPlay || model.crop != nil)
            if interval { IntervalMenu(model: model) }
        }
    }

    private var tools: some View {
        HStack(spacing: 14) {
            Group {
                button("rotate.left", "Rotate left (⌘L)", action: model.rotateLeft)
                button("rotate.right", "Rotate right (⌘R)", action: model.rotateRight)
                Button(action: model.toggleEditing) {
                    Label("Edit", systemImage: "slider.horizontal.3")
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .background(.white.opacity(model.isEditing ? 0.3 : 0.12), in: Capsule())
                }
                .buttonStyle(HoverButtonStyle()).help("Show or hide the edit panel (E)")
            }
            .disabled(!model.canEdit && !model.isEditing)
            if model.windowMode == .window {
                button("arrow.up.left.and.arrow.down.right", "Switch to full screen (F)", action: model.toggleWindowMode)
            } else {
                button("macwindow", "Switch to a window (F)", action: model.toggleWindowMode)
            }
        }
    }

    private func button(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15)).frame(width: 26, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle()).help(help).accessibilityLabel(help)
    }
}

private struct IntervalMenu: View {
    let model: ViewerModel
    @State private var interval = 3.0

    var body: some View {
        Picker("Time per photo", selection: $interval) {
            ForEach(Slideshow.intervals, id: \.self) { Text("\(Int($0)) sec").tag($0) }
        }
        .labelsHidden().fixedSize().controlSize(.small)
        .help("How long each photo stays up")
        .onAppear { interval = model.slideshow.interval }
        .onChange(of: interval) { _, value in model.setInterval(value) }
    }
}
