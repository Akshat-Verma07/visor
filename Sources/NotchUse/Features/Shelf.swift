import AppKit
import SwiftUI

/// Temporary file shelf. Dropped files are copied into
/// ~/Library/Application Support/NotchUse/Shelf so they survive the original moving,
/// and stay until removed or cleared.
///
/// A drop can arrive in three forms, and all are accepted:
///  1. File URLs: files dragged from Finder or most apps.
///  2. File promises: the file doesn't exist yet and is written when dropped
///     (the floating screenshot thumbnail, Photos, Mail attachments, browsers).
///  3. Raw image data: PNG or TIFF with no file at all.
final class ShelfModel: ObservableObject {
    @Published private(set) var items: [URL] = []

    let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("NotchUse/Shelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private let promiseQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init() { reload() }

    // MARK: - Reading the shelf

    /// Each drop lives in its own folder: Shelf/<uuid>/<file name>.
    func reload() {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
        var found: [(URL, Date)] = []
        for folder in folders {
            // If the folder can't be read, leave it alone; only delete folders we know are empty.
            guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                          options: [.skipsHiddenFiles]) else { continue }
            let created = (try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            if files.isEmpty {
                // Empty because the file was dragged out (moved) — but a brand-new folder may
                // still be waiting for a promised file to be written, so give it a minute.
                if Date().timeIntervalSince(created) > 60 { try? fm.removeItem(at: folder) }
                continue
            }
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                found.append((file, created))
            }
        }
        items = found.sorted { $0.1 < $1.1 }.map(\.0)
    }

    // MARK: - Adding

    /// Entry point for every drop on the notch.
    func accept(pasteboard: NSPasteboard) -> Bool {
        // 1. Real files.
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            add(urls: urls)
            return true
        }

        // 2. Promised files (e.g. the screenshot thumbnail before it's saved anywhere).
        if let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
           !receivers.isEmpty {
            for receiver in receivers {
                let folder = makeItemFolder()
                receiver.receivePromisedFiles(atDestination: folder, options: [:],
                                              operationQueue: promiseQueue) { [weak self] url, error in
                    if let error { NSLog("NotchUse: promised file failed: \(error)") }
                    else { NSLog("NotchUse: received promised file \(url.lastPathComponent)") }
                    DispatchQueue.main.async { self?.reload() }
                }
            }
            return true
        }

        // 3. Bare image data: save it as a PNG.
        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            return saveImage(data)
        }
        return false
    }

    func add(urls: [URL]) {
        let shelfPath = directory.standardizedFileURL.path
        let urls = urls.filter { $0.isFileURL && !$0.standardizedFileURL.path.hasPrefix(shelfPath) }
        guard !urls.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            for url in urls {
                let folder = self.makeItemFolder()
                do {
                    try FileManager.default.copyItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent))
                } catch {
                    NSLog("NotchUse: could not shelve \(url.path): \(error)")
                    try? FileManager.default.removeItem(at: folder)
                }
            }
            DispatchQueue.main.async { self.reload() }
        }
    }

    private func saveImage(_ data: Data) -> Bool {
        guard let rep = NSBitmapImageRep(data: data),
              let png = rep.representation(using: .png, properties: [:]) else { return false }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = makeItemFolder().appendingPathComponent("Image \(formatter.string(from: Date())).png")
        do {
            try png.write(to: url)
            reload()
            return true
        } catch {
            NSLog("NotchUse: could not save dropped image: \(error)")
            return false
        }
    }

    private func makeItemFolder() -> URL {
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: - Removing

    func remove(_ url: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        let folder = url.deletingLastPathComponent()
        if (try? fm.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
            try? fm.removeItem(at: folder)
        }
        reload()
    }

    func clear() {
        items.forEach { remove($0) }
        reload()
    }
}

/// Transparent container behind the SwiftUI content that receives drops.
/// Done in AppKit because SwiftUI's `.onDrop` only sees file URLs, not
/// file promises such as the screenshot thumbnail.
final class DropContainerView: NSView {
    var onDrop: ((NSPasteboard) -> Bool)?
    var onTargetChange: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes(
            [.fileURL, .png, .tiff]
            + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onTargetChange?(true)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func draggingExited(_ sender: NSDraggingInfo?) { onTargetChange?(false) }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onTargetChange?(false)
        return onDrop?(sender.draggingPasteboard) ?? false
    }
}

struct ShelfView: View {
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var state: NotchState

    var body: some View {
        Card {
            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 26))
                    Text("Drag files or screenshots onto the notch to keep them here")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .foregroundStyle(.white.opacity(state.dropTargeted ? 0.6 : 0.2))
                )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Shelf · \(shelf.items.count)")
                            .font(.system(size: 12, weight: .semibold))
                        Spacer()
                        Text("Drag out to use · double-click to open")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                        Button("Clear") { shelf.clear() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(shelf.items, id: \.self) { url in
                                ShelfItemView(url: url)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ShelfItemView: View {
    @EnvironmentObject var shelf: ShelfModel
    let url: URL

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 48, height: 48)
            Text(url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(4)
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(url) }
        }
    }
}
