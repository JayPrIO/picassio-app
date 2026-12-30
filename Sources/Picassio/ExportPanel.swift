import PicassioKit
import SwiftUI

struct ExportPanel: View {
    let model: ViewerModel
    @Bindable var job: ExportJob
    private static let sizes = [4096, 3072, 2048, 1600, 1280, 800]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export").font(.title2.bold())
            if job.isRunning { progress } else { choices }
        }
        .padding(22)
        .frame(width: 380)
        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.15)))
        .shadow(radius: 30)
    }

    @ViewBuilder private var choices: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 12) {
            if model.photos.count > 1 {
                row("Photos") {
                    Picker("Photos", selection: $job.wholeFolder) {
                        Text("This photo").tag(false)
                        Text("All \(model.photos.count) photos").tag(true)
                    }
                }
            }
            row("Format") {
                Picker("Format", selection: $job.options.format) {
                    ForEach(PhotoFormat.available) { Text($0.name).tag($0) }
                }
            }
            row("Quality") {
                HStack {
                    Slider(value: $job.options.quality, in: 0.3...1)
                    Text("\(Int((job.options.quality * 100).rounded()))%").monospacedDigit().frame(width: 42, alignment: .trailing)
                }
                .disabled(!job.options.format.hasQuality)
            }
            row("Size") {
                Picker("Size", selection: $job.options.maxDimension) {
                    Text("Full size").tag(Int?.none)
                    ForEach(Self.sizes, id: \.self) { Text("Longest side \($0) px").tag(Int?.some($0)) }
                }
            }
        }
        .labelsHidden()
        Text("Includes unsaved edits. Your original files don’t change.")
            .font(.callout).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        HStack {
            Spacer()
            Button("Cancel") { model.export = nil }
            Button("Choose Folder…") { Task { await model.runExport() } }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
    }

    private func row(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        GridRow {
            Text(title).foregroundStyle(.white.opacity(0.7)).gridColumnAlignment(.trailing)
            content()
        }
    }

    @ViewBuilder private var progress: some View {
        ProgressView(value: Double(job.done), total: Double(max(1, job.total)))
        HStack {
            Text(job.isCancelled ? "Stopping…" : "\(job.done) of \(job.total)").monospacedDigit().foregroundStyle(.white.opacity(0.7))
            Spacer()
            Button("Stop", action: job.cancel).disabled(job.isCancelled)
        }
    }
}
