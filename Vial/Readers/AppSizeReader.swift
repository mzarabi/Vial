import CoreServices
import Foundation

/// An installed app and the space its bundle takes up.
nonisolated struct AppSize: Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var bytes: UInt64
}

/// The installed apps, biggest first. Spotlight already knows their sizes, so nothing has to
/// walk their files, which takes seconds. An app Spotlight hasn't indexed is left out.
nonisolated enum AppSizeReader {
    static let folders = ["/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"]

    static func read(folders: [String] = folders) async -> [AppSize] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let apps = folders.flatMap { folder in
                    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
                    return names.filter { $0.hasSuffix(".app") }.compactMap { size(of: folder + "/" + $0) }
                }
                continuation.resume(returning: apps.sorted { $0.bytes > $1.bytes })
            }
        }
    }

    private static func size(of path: String) -> AppSize? {
        guard let item = MDItemCreate(nil, path as CFString),
              let bytes = MDItemCopyAttribute(item, "kMDItemPhysicalSize" as CFString) as? NSNumber else { return nil }
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return AppSize(id: path, name: name, bytes: bytes.uint64Value)
    }
}
