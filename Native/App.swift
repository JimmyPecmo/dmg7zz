import SwiftUI
import AppKit

let fm = FileManager.default

func read(_ url: URL) -> String {
    (try? String(contentsOf: url, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}

struct Sample {
    let time: Double
    let percent: Double
    let rate: Double
}

@MainActor final class Model: ObservableObject {
    @Published var destination = UserDefaults.standard.string(forKey: "destination")
        ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
    @Published var file: URL?
    @Published var stage = ""
    @Published var samples: [Sample] = []
    @Published var icon: NSImage?
    @Published var stopping = false
    @Published var position = ""
    var queue = [URL]()
    var directory: URL?
    var clock: Timer?
    var start = Date()
    var successes = 0, total = 0
    var errors = [String]()
    @Published var bundle: URL?
    var worker: Process?
    var elapsed: Double { samples.last?.time ?? 0 }
    var speed: Double { samples.last?.rate ?? 0 }

    func select(folder: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = folder
        panel.canCreateDirectories = folder
        panel.canChooseFiles = !folder
        panel.allowsMultipleSelection = !folder
        if !folder { panel.allowedFileTypes = ["dmg"] }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if folder {
            destination = url.path
            UserDefaults.standard.set(destination, forKey: "destination")
        } else { add(panel.urls) }
    }

    func add(_ urls: [URL]) {
        let images = urls.filter { $0.pathExtension.lowercased() == "dmg" }
        guard !images.isEmpty else { NSSound.beep(); return }
        queue += images
        total += images.count
        if file == nil { next() }
    }

    func next() {
        guard !queue.isEmpty else {
            file = nil
            let messages = errors
            let succeeded = successes
            errors = []; total = 0; successes = 0
            if !messages.isEmpty {
                let alert = NSAlert()
                alert.messageText = "dmg7zz"
                alert.informativeText = messages.joined(separator: "\n\n")
                alert.runModal()
            }
            if succeeded > 0 { NSWorkspace.shared.open(URL(fileURLWithPath: destination)) }
            return
        }
        position = "\(total - queue.count + 1) of \(total)"
        let image = queue.removeFirst()
        file = image
        samples = []; icon = nil; bundle = nil; stopping = false
        stage = "Reading disk image"
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        directory = dir
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: false,
                                   attributes: [.posixPermissions: 0o700])
            let p = Process()
            worker = p
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-f", Bundle.main.path(forResource: "engine", ofType: "zsh")!,
                           Bundle.main.bundlePath, image.path]
            p.environment = ProcessInfo.processInfo.environment.merging(
                ["DMG_DEST": destination, "DMG_UI": dir.path]) { _, new in new }
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            p.terminationHandler = { _ in
                DispatchQueue.main.async { self.finish(dir, image) }
            }
            try p.run()
            clock = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in self.tick(dir) }
        } catch {
            errors.append(error.localizedDescription)
            try? fm.removeItem(at: dir)
            worker = nil
            next()
        }
    }

    func finish(_ dir: URL, _ image: URL) {
        clock?.invalidate(); worker = nil
        let result = read(dir.appendingPathComponent("result"))
        let error = read(dir.appendingPathComponent("error"))
        if result == "0" { successes += 1 }
        if !error.isEmpty { errors.append(error) }
        else if result != "0" && result != "2" { errors.append("Could not install \(image.lastPathComponent). Check ~/Library/Logs/dmg7zz.") }
        try? fm.removeItem(at: dir)
        next()
    }

    func cancel() {
        guard let dir = directory else { return }
        stopping = fm.createFile(atPath: dir.appendingPathComponent("cancel").path, contents: nil)
    }

    func tick(_ dir: URL) {
        let phase = read(dir.appendingPathComponent("phase"))
        if !phase.isEmpty && phase != stage {
            stage = phase
            if phase == "Extracting" { start = Date() }
        }
        if icon == nil {
            let path = read(dir.appendingPathComponent("root"))
            if !path.isEmpty { loadIcon(URL(fileURLWithPath: path)) }
        }
        guard stage == "Extracting",
              let handle = try? FileHandle(forReadingFrom: dir.appendingPathComponent("progress")) else { return }
        defer { try? handle.close() }
        let end = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: end > 4096 ? end - 4096 : 0)
        let text = String(decoding: handle.readData(ofLength: 4096), as: UTF8.self)
        guard let match = text.range(of: #"[0-9]{1,3}%"#, options: [.regularExpression, .backwards]),
              let pct = Double(text[match].dropLast()), pct <= 100 else { return }
        let t = Date().timeIntervalSince(start)
        let old = samples.last(where: { t - $0.time >= 3 }) ?? samples.first
        let rate = max(0, pct - (old?.percent ?? pct)) / max(0.1, t - (old?.time ?? t))
        samples.append(Sample(time: t, percent: pct, rate: rate))
        if samples.count > 150 { samples.removeFirst() }
    }

    func loadIcon(_ root: URL) {
        // Only inspect the root and one enclosing volume folder.
        func children(_ u: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil,
                                          options: [.skipsHiddenFiles]))?.filter {
                let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                return v?.isDirectory == true && v?.isSymbolicLink == false
            } ?? []
        }
        if bundle == nil {
            let dirs = children(root)
            let apps = (dirs + dirs.filter { $0.pathExtension != "app" }.flatMap(children))
                .filter { $0.pathExtension == "app" }
            if apps.count == 1 { bundle = apps[0] }
        }
        guard let app = bundle else { return }
        let contents = app.appendingPathComponent("Contents")
        let plist = contents.appendingPathComponent("Info.plist")
        let resources = contents.appendingPathComponent("Resources")
        guard [contents, plist, resources].allSatisfy({
            (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
        }), let info = NSDictionary(contentsOf: plist),
              let name = info["CFBundleIconFile"] as? String, !name.contains("/"),
              !name.isEmpty else { return }
        let icns = resources.appendingPathComponent(name.hasSuffix(".icns") ? name : name + ".icns")
        guard (try? icns.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
              fm.fileExists(atPath: icns.path) else { return }
        icon = NSWorkspace.shared.icon(forFile: app.path)
    }
}
