import SwiftUI
import AppKit

struct RateGraph: View {
    let points: [Sample]
    var body: some View {
        Canvas { ctx, size in
            let ceiling = max(1, points.map(\.rate).max() ?? 1)
            let span = max(15, (points.last?.time ?? 0) - (points.first?.time ?? 0))
            var grid = Path()
            for i in 1...5 {
                let y = size.height * CGFloat(i) / 6
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(grid, with: .color(.secondary.opacity(0.15)))
            var curve = Path()
            var x = 0.0
            for (index, sample) in points.enumerated() {
                x = (sample.time - points[0].time) / span * size.width
                let point = CGPoint(x: x, y: size.height * (1 - 0.94 * sample.rate / ceiling))
                if index == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
            }
            ctx.stroke(curve, with: .color(.accentColor), lineWidth: 2)
            curve.addLine(to: CGPoint(x: x, y: size.height))
            curve.addLine(to: CGPoint(x: 0, y: size.height))
            curve.closeSubpath()
            ctx.fill(curve, with: .color(.accentColor.opacity(0.22)))
        }
        .frame(height: 86).background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    @AppStorage("expanded") var expanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let file = model.file {
                HStack(alignment: .top, spacing: 14) {
                    Image(nsImage: model.icon ?? NSWorkspace.shared.icon(forFile: file.path))
                        .resizable().frame(width: 68, height: 68)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.bundle?.lastPathComponent ?? file.lastPathComponent)
                            .font(.headline).lineLimit(1).truncationMode(.middle)
                        HStack {
                            Text(model.stopping ? "Stopping…" : model.stage)
                            Spacer()
                            if model.stage == "Extracting", let s = model.samples.last {
                                Text("\(Int(s.percent))%").monospacedDigit()
                            }
                        }
                        if model.stage == "Extracting", let s = model.samples.last {
                            ProgressView(value: s.percent, total: 100).tint(.accentColor)
                        } else { ProgressView().progressViewStyle(.linear) }
                        if expanded {
                            RateGraph(points: model.samples)
                            Text(String(format: "Extraction rate · %.1f %%/s", model.speed))
                                .font(.caption).foregroundStyle(.secondary)
                            if model.stage == "Extracting", model.speed > 0, model.elapsed > 3,
                               let s = model.samples.last {
                                Text("About \(Int(ceil((100 - s.percent) / model.speed))) s left to extract")
                            }
                            Text(model.destination).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                HStack {
                    Button { withAnimation { expanded.toggle() } } label: {
                        Label(expanded ? "Fewer Details" : "More Details",
                              systemImage: expanded ? "chevron.up" : "chevron.down")
                    }.buttonStyle(.plain)
                    Spacer()
                    Text(model.position).foregroundStyle(.secondary)
                    Button("Cancel") { model.cancel() }
                        .disabled(model.stage != "Extracting" || model.stopping)
                }
            } else {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("dmg7zz").font(.largeTitle.bold())
                        Text("Drop disk images here or select a DMG.").foregroundStyle(.secondary)
                    }
                }
                Divider()
                Text("Install in").font(.caption).foregroundStyle(.secondary)
                Label(model.destination, systemImage: "folder").lineLimit(1).truncationMode(.middle)
                HStack {
                    Button("Change Destination…") { model.select(folder: true) }
                    Spacer()
                    Button("Select DMG…") { model.select(folder: false) }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22).frame(width: 470).fixedSize()
        .dropDestination(for: URL.self) { urls, _ in model.add(urls); return true }
    }
}

@main @MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model()
    var window: NSWindow!
    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let host = NSHostingController(rootView: Panel(model: model))
        host.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
        window = NSWindow(contentViewController: host)
        window.title = "dmg7zz"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        model.add(urls)
        window?.makeKeyAndOrderFront(nil)
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { model.file == nil }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.file == nil ? .terminateNow : .terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
