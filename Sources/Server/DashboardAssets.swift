import Foundation

/// Keep the dashboard from the same build for the lifetime of this server.
/// A checkout rebuild may replace dist while this process is still running.
struct DashboardAssets: Sendable {
    private let files: [String: Data]

    init(directory: String) throws {
        let root = URL(fileURLWithPath: directory).standardizedFileURL
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let entries = FileManager.default.enumerator(atPath: root.path)
        var files: [String: Data] = [:]
        while let path = entries?.nextObject() as? String {
            let file = root.appendingPathComponent(path)
            if file.lastPathComponent.hasPrefix(".") { entries?.skipDescendants(); continue }
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            files["/" + path] = try Data(contentsOf: file)
        }
        self.files = files
    }

    static func assetPath(for requestPath: String) -> String? {
        let path = requestPath.removingPercentEncoding ?? requestPath
        let segments = path.split(separator: "/")
        guard !segments.contains(where: { $0 == "." || $0 == ".." }), !path.contains("\0"), !path.hasPrefix("/api/"), !path.hasPrefix("/ws/") else { return nil }
        if path == "/" || path.hasPrefix("/hosts/") || segments.last?.contains(".") != true { return "/index.html" }
        return path
    }

    func data(for path: String) -> Data? { files[path] }
}
