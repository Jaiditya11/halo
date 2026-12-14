import AppKit
import UniformTypeIdentifiers

/// A file staged in Halo's workspace so Claude Code can read it.
struct Attachment: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case image, pdf, file }

    var id = UUID()
    var kind: Kind
    /// Original file name shown to the user.
    var name: String
    /// Staged copy inside the workspace.
    var path: String

    var url: URL { URL(fileURLWithPath: path) }
}

/// Copies dropped/pasted/picked content into the workspace.
enum AttachmentStager {
    static let imageTypes: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp"]
    static let maxFileBytes = 30 * 1024 * 1024

    enum StageError: LocalizedError {
        case tooLarge(String), unreadable(String), folder(String)
        var errorDescription: String? {
            switch self {
            case .tooLarge(let n): return "\(n) is larger than 30 MB."
            case .unreadable(let n): return "Couldn't read \(n)."
            case .folder(let n): return "\(n) is a folder; attach files instead."
            }
        }
    }

    private static var directory: URL {
        let dir = SettingsStore.workspaceURL.appendingPathComponent("attachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func stage(fileAt source: URL) throws -> Attachment {
        let name = source.lastPathComponent
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDir) else { throw StageError.unreadable(name) }
        if isDir.boolValue { throw StageError.folder(name) }
        let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size > maxFileBytes { throw StageError.tooLarge(name) }

        let destination = uniqueURL(for: name)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            throw StageError.unreadable(name)
        }
        return Attachment(kind: kind(forExtension: source.pathExtension), name: name, path: destination.path)
    }

    /// Pasted/dragged image data without a file (screenshots, images copied from browsers).
    static func stage(image: NSImage, suggestedName: String = "Pasted image") throws -> Attachment {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw StageError.unreadable(suggestedName)
        }
        let fileName = "\(suggestedName).png"
        let destination = uniqueURL(for: fileName)
        try png.write(to: destination)
        return Attachment(kind: .image, name: fileName, path: destination.path)
    }

    static func kind(forExtension ext: String) -> Attachment.Kind {
        let ext = ext.lowercased()
        if imageTypes.contains(ext) { return .image }
        if ext == "pdf" { return .pdf }
        return .file
    }

    /// A fresh path in the attachments folder (for content written by something else, e.g. screenshots).
    static func newURL(for name: String) -> URL { uniqueURL(for: name) }

    private static func uniqueURL(for name: String) -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-")
        return directory.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(safe)")
    }
}

/// Reads attachable content from a pasteboard (paste and drag share this).
enum PasteboardReader {
    /// File URLs first; otherwise raw image data. Returns nil if there's nothing attachable
    /// (plain text should be pasted as text).
    @MainActor
    static func attachments(from pasteboard: NSPasteboard) -> (items: [Attachment], errors: [String])? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return stage(urls)
        }
        if pasteboard.canReadObject(forClasses: [NSImage.self], options: nil),
           pasteboard.string(forType: .string) == nil,
           let image = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage {
            do { return ([try AttachmentStager.stage(image: image)], []) } catch { return ([], [error.localizedDescription]) }
        }
        return nil
    }

    static func stage(_ urls: [URL]) -> (items: [Attachment], errors: [String]) {
        var items: [Attachment] = [], errors: [String] = []
        for url in urls {
            do { items.append(try AttachmentStager.stage(fileAt: url)) } catch { errors.append(error.localizedDescription) }
        }
        return (items, errors)
    }
}
