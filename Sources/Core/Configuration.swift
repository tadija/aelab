import Foundation
import Crypto
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public struct AEError: Error, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ message: String) { description = message }
}
public struct RevisionConflict: Error, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ description: String) { self.description = description }
}
public enum HostTransport: String, Codable, Sendable { case ssh, local, daemon }
public struct Host: Codable, Sendable, Identifiable {
    public var id: String { nameID(name) }
    public var name: String
    public var destination: String
    public var daemon: String?
    public var transport: HostTransport?
    public var isLocal: Bool { transport == .local }
    var executionPaths: [String] = []
    public var port: Int?
    public var dockerContext: String?
    public var background: String?
    public var foreground: String?
    /// Terminal font family, installed on the devices that open the dashboard.
    public var font: String?
    public var tint: String?
    public var projects: [Project] = []
    public var services: [Service] = []
    public var tools: [String] = []
    public var unknown: UnknownKeys = [:]
    public init(name: String, destination: String = "", port: Int? = nil, transport: HostTransport? = nil) {
        self.name = name; self.destination = destination; self.port = port; self.transport = transport
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case name, destination, transport, daemon, port, background, foreground, font, tint, projects, services, tools, dockerContext }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unknown = try UnknownKeys(from: decoder, besides: CodingKeys.self, retired: ["plugins"])
        name = try c.decode(String.self, forKey: .name)
        projects = try c.decodeIfPresent([Project].self, forKey: .projects) ?? []
        services = try c.decodeIfPresent([Service].self, forKey: .services) ?? []
        tools = try c.decodeIfPresent([String].self, forKey: .tools) ?? []
        destination = try c.decodeIfPresent(String.self, forKey: .destination) ?? ""
        daemon = try c.decodeIfPresent(String.self, forKey: .daemon)
        transport = try c.decodeIfPresent(HostTransport.self, forKey: .transport)
        dockerContext = try c.decodeIfPresent(String.self, forKey: .dockerContext)
        port = try c.decodeIfPresent(Int.self, forKey: .port)
        background = try c.decodeIfPresent(String.self, forKey: .background); tint = try c.decodeIfPresent(String.self, forKey: .tint)
        foreground = try c.decodeIfPresent(String.self, forKey: .foreground); font = try c.decodeIfPresent(String.self, forKey: .font)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(projects, forKey: .projects); try c.encode(services, forKey: .services); try c.encode(tools, forKey: .tools)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(destination.isEmpty ? nil : destination, forKey: .destination)
        try c.encodeIfPresent(dockerContext, forKey: .dockerContext)
        try c.encodeIfPresent(daemon, forKey: .daemon)
        try c.encodeIfPresent(transport, forKey: .transport); try c.encodeIfPresent(port, forKey: .port)
        try c.encodeIfPresent(background, forKey: .background); try c.encodeIfPresent(tint, forKey: .tint)
        try c.encodeIfPresent(foreground, forKey: .foreground); try c.encodeIfPresent(font, forKey: .font)
        try unknown.encodeKeys(to: encoder)
    }
}
public struct Project: Codable, Sendable, Identifiable {
    public var id: String { nameID(name) }
    public var name: String
    public var directory: String
    public var session: String?
    public var unknown: UnknownKeys = [:]
    enum CodingKeys: String, CodingKey, CaseIterable { case name, directory = "dir", session }
}
extension Project {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        directory = try c.decode(String.self, forKey: .directory)
        session = try c.decodeIfPresent(String.self, forKey: .session)
        unknown = try UnknownKeys(from: decoder, besides: CodingKeys.self)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(directory, forKey: .directory)
        try c.encodeIfPresent(session, forKey: .session)
        try unknown.encodeKeys(to: encoder)
    }
}
public enum Provider: String, Codable, Sendable { case systemd, launchd, docker, compose }
public struct Service: Codable, Sendable, Identifiable {
    public var id: String { nameID(name) }
    public var name: String
    public var provider: Provider
    public var target: String
    public var directory: String?
    public var files: [String]?
    public var environmentFile: String?
    public var plist: String?
    public var logFiles: [String]?
    public var userUnit: Bool?
    public var sudo: Bool?
    public var unknown: UnknownKeys = [:]
    enum CodingKeys: String, CodingKey, CaseIterable { case name, provider, target, directory, files, environmentFile, plist, logFiles, userUnit, sudo }
}
extension Service {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        provider = try c.decode(Provider.self, forKey: .provider)
        target = try c.decode(String.self, forKey: .target)
        directory = try c.decodeIfPresent(String.self, forKey: .directory)
        files = try c.decodeIfPresent([String].self, forKey: .files)
        environmentFile = try c.decodeIfPresent(String.self, forKey: .environmentFile)
        plist = try c.decodeIfPresent(String.self, forKey: .plist)
        logFiles = try c.decodeIfPresent([String].self, forKey: .logFiles)
        userUnit = try c.decodeIfPresent(Bool.self, forKey: .userUnit)
        sudo = try c.decodeIfPresent(Bool.self, forKey: .sudo)
        unknown = try UnknownKeys(from: decoder, besides: CodingKeys.self, retired: ["project", "tool"])
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(provider, forKey: .provider)
        try c.encode(target, forKey: .target)
        try c.encodeIfPresent(directory, forKey: .directory)
        try c.encodeIfPresent(files, forKey: .files)
        try c.encodeIfPresent(environmentFile, forKey: .environmentFile)
        try c.encodeIfPresent(plist, forKey: .plist)
        try c.encodeIfPresent(logFiles, forKey: .logFiles)
        try c.encodeIfPresent(userUnit, forKey: .userUnit)
        try c.encodeIfPresent(sudo, forKey: .sudo)
        try unknown.encodeKeys(to: encoder)
    }
}
public struct Tool: Codable, Sendable, Identifiable {
    public var directory: String? = nil
    public var id: String { nameID(name) }
    public var name: String
    public var executable: String
    public var arguments: [String]
    public var altArguments: [String]? = nil
    public var yoloArguments: [String]?
    public var unknown: UnknownKeys = [:]
    enum CodingKeys: String, CodingKey, CaseIterable { case directory, name, executable, arguments, altArguments, yoloArguments }
}
extension Tool {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        directory = try c.decodeIfPresent(String.self, forKey: .directory)
        name = try c.decode(String.self, forKey: .name)
        executable = try c.decode(String.self, forKey: .executable)
        arguments = try c.decode([String].self, forKey: .arguments)
        altArguments = try c.decodeIfPresent([String].self, forKey: .altArguments)
        yoloArguments = try c.decodeIfPresent([String].self, forKey: .yoloArguments)
        unknown = try UnknownKeys(from: decoder, besides: CodingKeys.self)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(directory, forKey: .directory)
        try c.encode(name, forKey: .name)
        try c.encode(executable, forKey: .executable)
        try c.encode(arguments, forKey: .arguments)
        try c.encodeIfPresent(altArguments, forKey: .altArguments)
        try c.encodeIfPresent(yoloArguments, forKey: .yoloArguments)
        try unknown.encodeKeys(to: encoder)
    }
}
public struct TTYButton: Codable, Sendable {
    public var key: String
    public var label: String
    public static func supports(_ key: String) -> Bool {
        if key.range(of: "^ctrl-[a-z]$", options: .regularExpression) != nil { return true }
        switch key {
        case "alt", "shift", "reload-tty", "tmux-zoom", "tmux-mouse", "up", "down", "left", "right", "escape", "tab", "enter", "backspace", "delete", "home", "end", "page-up", "page-down", "copy", "paste", "reconnect", "scroll-up", "scroll-down", "copy-mode", "tmux-window", "tmux-split-horizontal", "tmux-split-vertical": return true
        default: return false
        }
    }
}
public struct Configuration: Codable, Sendable {
    public var version: Int = 1
    public var ttyButtons: [TTYButton] = []
    public var tools: [Tool] = []
    public var paths: [String] = []
    public var hosts: [Host] = []
    public var unknown: UnknownKeys = [:]
    public init() {}
    enum CodingKeys: String, CodingKey, CaseIterable { case version, tools, paths, hosts, ttyButtons }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        guard version == 1 else { throw AEError("Unsupported configuration version; expected 1") }
        unknown = try UnknownKeys(from: decoder, besides: CodingKeys.self, retired: ["plugins"])
        tools = try c.decodeIfPresent([Tool].self, forKey: .tools) ?? []
        paths = try c.decodeIfPresent([String].self, forKey: .paths) ?? []
        ttyButtons = try c.decodeIfPresent([TTYButton].self, forKey: .ttyButtons) ?? []
        hosts = try c.decode([Host].self, forKey: .hosts)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version); try c.encode(ttyButtons, forKey: .ttyButtons); try c.encode(tools, forKey: .tools)
        try c.encode(paths, forKey: .paths); try c.encode(hosts, forKey: .hosts)
        try unknown.encodeKeys(to: encoder)
    }
    public func host(_ id: String) throws -> Host {
        guard var host = hosts.first(where: { $0.id == id }) else { throw AEError("Unknown approved host: \(id)") }
        host.executionPaths = paths; return host
    }
    public func enabledTools(_ host: Host) -> [Tool] { tools.filter { host.tools.contains($0.id) } }
    /// Only transfer retained terminal context when the host itself is unchanged.
    public func renamedHosts(to updated: Configuration) -> [String: String] {
        let removed = hosts.filter { old in !updated.hosts.contains { $0.id == old.id } }
        let added = updated.hosts.filter { new in !hosts.contains { $0.id == new.id } }
        func sameConnection(_ a: Host, _ b: Host) -> Bool {
            (a.transport ?? .ssh) == (b.transport ?? .ssh) && a.destination == b.destination && a.port == b.port && ((a.transport ?? .ssh) != .daemon || a.daemon == b.daemon)
        }
        var result: [String: String] = [:]
        for old in removed {
            let matches = added.filter { sameConnection(old, $0) }
            if matches.count == 1, let new = matches.first, removed.filter({ sameConnection($0, new) }).count == 1 { result[old.id] = new.id }
        }
        return result
    }
    public func validate() throws {
        guard ttyButtons.count <= 64, Set(ttyButtons.map(\.key)).count == ttyButtons.count,
              ttyButtons.allSatisfy({ TTYButton.supports($0.key) && !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.label.count <= 40 && !$0.label.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) }) else { throw AEError("Invalid ttyButtons: use unique supported keys and labels of 1–40 characters (maximum 64 buttons)") }

        guard hosts.count <= 64, hosts.reduce(0, { $0 + $1.projects.count }) <= 512, hosts.reduce(0, { $0 + $1.services.count }) <= 512, tools.count <= 256 else { throw AEError("Configuration entry limit exceeded") }
        guard version == 1 else { throw AEError("Unsupported config version") }
        func ids(_ values: [String]) throws {
            guard Set(values).count == values.count else { throw AEError("Names must produce unique URL identifiers within each collection") }; guard values.allSatisfy(validID) else { throw AEError("Names must contain a letter or number and produce an identifier of at most 64 characters") }
        }
        try ids(hosts.map(\.id)); try ids(tools.map(\.id))
        guard paths.count <= 64, Set(paths).count == paths.count else { throw AEError("paths must contain at most 64 unique directories") }
        for directory in paths {
            try absolutePath(directory)
            guard !directory.contains(":"), !directory.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { throw AEError("paths must not contain colons or control characters") }
        }
        for t in tools {
            if let directory = t.directory { try absolutePath(directory) }
            guard !t.name.isEmpty, !t.executable.isEmpty, !t.executable.hasPrefix("-"), !t.executable.contains("\0"), !t.executable.contains("\n"), t.executable.utf8.count <= 4096, t.arguments.count <= 64, (t.yoloArguments?.count ?? 0) <= 64, (t.altArguments?.count ?? 0) <= 64,
                  (t.arguments + (t.altArguments ?? []) + (t.yoloArguments ?? [])).allSatisfy({ !$0.contains("\0") && $0.utf8.count <= 8192 }) else { throw AEError("Invalid tool command") }
        }
        for h in hosts {
            guard !h.name.isEmpty, [h.background, h.foreground, h.tint].allSatisfy({ $0 == nil || $0!.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil }) else { throw AEError("Invalid host \(h.id)") }
            if let font = h.font {
                guard font.utf16.count <= 64, font.range(of: "^[\\p{L}\\p{N}][\\p{L}\\p{N} ._+-]*\\z", options: .regularExpression) != nil else { throw AEError("Terminal font on \(h.id) must be one font name of up to 64 letters, digits, spaces and . _ + -") }
            }
            if h.isLocal {
                guard h.destination.isEmpty, h.port == nil else { throw AEError("Local host \(h.id) must not specify an SSH destination or port") }
            } else if h.transport == .daemon {
                guard let identity = h.daemon, UUID(uuidString: identity) != nil else { throw AEError("Daemon host requires a paired connection ID") }
                guard h.destination.isEmpty || (!h.destination.hasPrefix("-") && h.destination.range(of: "^[A-Za-z0-9_.@:\\[\\]-]+$", options: .regularExpression) != nil), h.port == nil || (1...65535).contains(h.port!) else { throw AEError("Invalid retained SSH destination") }
            } else {
                guard !h.destination.isEmpty, !h.destination.hasPrefix("-"), h.destination.range(of: "^[A-Za-z0-9_.@:\\[\\]-]+$", options: .regularExpression) != nil,
                      h.port == nil || (1...65535).contains(h.port!) else { throw AEError("Invalid SSH host \(h.id)") }
            }
            try ids(h.tools)
            guard h.tools.allSatisfy({ id in tools.contains { $0.id == id } }) else { throw AEError("Unknown enabled tool on \(h.id)") }
            if let context = h.dockerContext { try ServiceCommands.validateDockerContext(context) }
            let projects = h.projects, services = h.services
            try ids(projects.map(\.id)); try ids(services.map(\.id))
            for p in projects {
                guard !p.name.isEmpty else { throw AEError("Project name is required") }; try absolutePath(p.directory)
                if let session = p.session { try validateSession(session) }
            }
            for s in services {
                guard !s.name.isEmpty else { throw AEError("Service name is required") }
                if s.provider == .launchd { try ServiceCommands.validateLaunchdTarget(s.target) }
                else { guard !s.target.hasPrefix("-"), s.target.range(of: "^[A-Za-z0-9_][A-Za-z0-9_.@:-]*$", options: .regularExpression) != nil else { throw AEError("Invalid service target") } }
                if let plist = s.plist { guard s.provider == .launchd else { throw AEError("plist only applies to launchd") }; try HostPath.validate(plist) }
                if let files = s.logFiles {
                    guard s.provider == .launchd, files.count <= 8 else { throw AEError("logFiles only applies to launchd (at most 8 paths)") }
                    for file in files { try HostPath.validate(file) }
                }
                if let d = s.directory { try absolutePath(d) }
                for f in s.files ?? [] { try absolutePath(f) }
                if let f = s.environmentFile { try absolutePath(f) }
                if s.userUnit == true && s.provider != .systemd { throw AEError("userUnit only applies to systemd") }
                if s.sudo == true && ![.systemd, .launchd].contains(s.provider) { throw AEError("sudo only applies to systemd/launchd") }
            }
        }
    }
}

/// Keep the configured key bar readable without changing the raw file editor's formatting.
public func configurationData(_ config: Configuration) throws -> Data {
    let encoder = jsonEncoder; encoder.outputFormatting.insert(.withoutEscapingSlashes)
    var text = String(decoding: try encoder.encode(config), as: UTF8.self)
    if !config.ttyButtons.isEmpty {
        let expression = try NSRegularExpression(pattern: #"("ttyButtons"\s*:\s*\[).*?(\n  \])"#, options: [.dotMatchesLineSeparators])
        if let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range(at: 0), in: text) {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let rows = try config.ttyButtons.map { "    " + String(decoding: try encoder.encode($0), as: UTF8.self) }
            text.replaceSubrange(range, with: "\"ttyButtons\" : [\n" + rows.joined(separator: ",\n") + "\n  ]")
        }
    }
    return Data((text + "\n").utf8)
}

/// Derived identity is independent of row order and filesystem paths.
public func nameID(_ name: String) -> String {
    let plain = name.decomposedStringWithCompatibilityMapping.unicodeScalars.filter { !CharacterSet.nonBaseCharacters.contains($0) }
    let lower = String(String.UnicodeScalarView(plain)).lowercased()
    return lower.components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.").inverted).filter { !$0.isEmpty }.joined(separator: "-")
}

public func validID(_ value: String) -> Bool { value.range(of: "^[A-Za-z0-9.][A-Za-z0-9_.-]{0,63}$", options: .regularExpression) != nil && value.range(of: "[A-Za-z0-9]", options: .regularExpression) != nil }
public func validateSession(_ value: String) throws {
    guard value.range(of: "^[A-Za-z0-9][A-Za-z0-9_-]{0,95}$", options: .regularExpression) != nil else { throw AEError("Invalid tmux session name") }
}
public func absolutePath(_ value: String) throws {
    guard value.hasPrefix("/"), !value.contains("\0"), !value.contains("\n"), value.utf8.count <= 4096 else { throw AEError("Expected an absolute host path") }
}
public func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
public func command(_ args: [String]) -> String { args.map(quote).joined(separator: " ") }
public var jsonEncoder: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }
public func revision(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
public struct ConfigDocument: Codable, Sendable { public var content: String; public var revision: String }
public struct ConfigSnapshot: Codable, Sendable { public var config: Configuration; public var revision: String }

/// All clients lock the same inode. External editors must use `aelab config apply` for CAS guarantees.
public actor ConfigStore {
    public let home: URL
    public init(home: URL) throws {
        self.home = home
        for path in ["config", "state"] {
            let url = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
    }
    public func read() throws -> ConfigSnapshot {
        let data = try Data(contentsOf: home.appendingPathComponent("config/aelab.json"))
        let config = try JSONDecoder().decode(Configuration.self, from: data); try config.validate()
        return ConfigSnapshot(config: config, revision: revision(data))
    }
    /// The template supplies the supported tools; those installed on this machine start enabled.
    public func initialize(template: Configuration? = nil, searchPath: String = ProcessInfo.processInfo.environment["PATH"] ?? "") throws {
        let path = home.appendingPathComponent("config/aelab.json")
        guard !FileManager.default.fileExists(atPath: path.path) else { throw AEError("Configuration already exists") }
        var config = template ?? Configuration(); config.hosts = [Host(name: "localhost", transport: .local)]
        let directories = config.paths + searchPath.split(separator: ":").map(String.init)
        config.hosts[0].tools = config.tools.filter { Self.isInstalled($0.executable, directories: directories) }.map(\.id)
        try write(config, expected: nil)
    }
    /// Checks files only; candidates are never run.
    private static func isInstalled(_ executable: String, directories: [String]) -> Bool {
        let candidates = executable.hasPrefix("/") ? [executable] : directories.filter { $0.hasPrefix("/") }.map { "\($0)/\(executable)" }
        return candidates.contains { path in
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
        }
    }
    /// First-run/update setup never replaces existing entries or credentials.
    public func initializeIfNeeded(template: Configuration? = nil) throws {
        let path = home.appendingPathComponent("config/aelab.json")
        if !FileManager.default.fileExists(atPath: path.path) { try initialize(template: template); return }
        let snapshot = try read()
        guard !snapshot.config.hosts.contains(where: { $0.isLocal || $0.destination == "localhost" }) else { return }
        var config = snapshot.config
        config.hosts.append(Host(name: "localhost", transport: .local))
        try write(config, expected: snapshot.revision)
        try audit("config", host: "central", target: "localhost", outcome: "default-host-added", initiator: "local-cli")
    }
    public func write(_ config: Configuration, expected: String?) throws {
        try config.validate()
        try commit(configurationData(config), expected: expected)
    }
    private func commit(_ data: Data, expected: String?) throws {
        let lockFD = open(home.appendingPathComponent("config/.lock").path, O_CREAT | O_RDWR, 0o600)
        guard lockFD >= 0 else { throw AEError("Cannot open configuration lock") }
        defer { _ = flock(lockFD, LOCK_UN); _ = close(lockFD) }
        guard flock(lockFD, LOCK_EX) == 0 else { throw AEError("Cannot lock configuration") }
        let url = home.appendingPathComponent("config/aelab.json")
        if let expected { guard try readDocument().revision == expected else { throw RevisionConflict("Configuration changed; reload before saving") } }
        else if FileManager.default.fileExists(atPath: url.path) { throw RevisionConflict("Expected revision required") }
        let previous = try? JSONDecoder().decode(Configuration.self, from: Data(contentsOf: url))
        let updated = try JSONDecoder().decode(Configuration.self, from: data)
        try updated.rejectNewUnknownKeys(saved: previous)
        try atomicPrivateWrite(data, to: url)
        if let previous {
            let renames = previous.renamedHosts(to: updated)
            if !renames.isEmpty, var sections = try? sectionState() {
                for (from, to) in renames { if let value = sections.removeValue(forKey: from) { sections[to] = value } }
                // Preferences are best effort; a failed state write must not report an already-saved config as failed.
                try? atomicPrivateWrite(jsonEncoder.encode(sections), to: home.appendingPathComponent("state/sections.json"))
            }
        }
    }
    public func readDocument() throws -> ConfigDocument {
        let data: Data
        do { data = try Data(contentsOf: home.appendingPathComponent("config/aelab.json")) }
        catch { throw AEError("Cannot read the main configuration file") }
        guard let content = String(data: data, encoding: .utf8) else { throw AEError("Configuration must be UTF-8 text") }
        return ConfigDocument(content: content, revision: revision(data))
    }
    /// Unknown keys are refused unless the saved configuration already has them.
    public static func validateDocument(_ content: String, saved: Configuration? = nil) throws -> Configuration {
        guard content.utf8.count <= 1_048_576 else { throw AEError("Configuration is too large") }
        let config: Configuration
        do { config = try JSONDecoder().decode(Configuration.self, from: Data(content.utf8)) }
        catch let error as DecodingError {
            switch error {
            case .keyNotFound(let key, let context): throw AEError("Missing \(key.stringValue) at \(context.codingPath.map(\.stringValue).joined(separator: "."))")
            case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context): throw AEError("Invalid JSON/configuration at \(context.codingPath.map(\.stringValue).joined(separator: ".")): \(context.debugDescription)")
            @unknown default: throw AEError("Invalid configuration JSON")
            }
        }
        try config.rejectNewUnknownKeys(saved: saved); try config.validate(); return config
    }
    public func writeDocument(_ document: ConfigDocument) throws {
        _ = try Self.validateDocument(document.content, saved: try? read().config)
        try commit(Data(document.content.utf8), expected: document.revision)
    }
    private static let sectionKeys = Set(["hosts", "shells", "projects", "services", "tools"])
    public func sectionState() throws -> [String: [String: Bool]] {
        let url = home.appendingPathComponent("state/sections.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return try JSONDecoder().decode([String: [String: Bool]].self, from: Data(contentsOf: url)).mapValues { $0.filter { Self.sectionKeys.contains($0.key) } }
    }
    public func saveSections(host: String, sections: [String: Bool]) throws {
        guard try host == "overview" || read().config.hosts.contains(where: { $0.id == host }) else { throw AEError("Unknown host") }
        guard Set(sections.keys).isSubset(of: Self.sectionKeys) else { throw AEError("Unknown section") }
        let configured = Set(try read().config.hosts.map(\.id) + ["overview"])
        var state = try sectionState().filter { configured.contains($0.key) }
        state[host] = sections
        try atomicPrivateWrite(jsonEncoder.encode(state), to: home.appendingPathComponent("state/sections.json"))
    }
    public func audit(_ operation: String, host: String, target: String, outcome: String, initiator: String = "admin") throws {
        struct Entry: Codable { let time: String; let initiator: String; let operation: String; let host: String; let target: String; let outcome: String }
        let entry = Entry(time: ISO8601DateFormatter().string(from: Date()), initiator: initiator, operation: operation, host: host, target: target, outcome: outcome)
        var data = try JSONEncoder().encode(entry); data.append(10)
        do {
            try AuditLog(directory: home.appendingPathComponent("state")).append(data)
        } catch {
            if outcome != "requested" { throw AuditCompletionFailure() }
            throw error
        }
    }
}
public func atomicPrivateWrite(_ data: Data, to url: URL, overwrite: Bool = true) throws {
    let temp = url.deletingLastPathComponent().appendingPathComponent(".write-\(UUID().uuidString)")
    guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else { throw AEError("Cannot write file") }
    defer { try? FileManager.default.removeItem(at: temp) }
    let fd = open(temp.path, O_RDONLY)
    guard fd >= 0 else { throw AEError("Cannot open temporary file") }
    _ = fsync(fd); _ = close(fd)
    let result = overwrite ? rename(temp.path, url.path) : link(temp.path, url.path)
    guard result == 0 else { throw AEError("Cannot atomically save file (it may already exist)") }
    let directoryFD = open(url.deletingLastPathComponent().path, O_RDONLY)
    if directoryFD >= 0 { _ = fsync(directoryFD); _ = close(directoryFD) }
}

private func systemWrite(_ fd: Int32, _ bytes: UnsafeRawPointer?, _ count: Int) -> Int {
#if os(Linux)
    return Glibc.write(fd, bytes, count)
#else
    return Darwin.write(fd, bytes, count)
#endif
}
