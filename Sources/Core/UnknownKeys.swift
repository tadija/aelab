import Foundation

/// A configuration value this version does not use, kept so that saving never loses it.
public enum JSONValue: Codable, Sendable, Equatable {
    case null, bool(Bool), integer(Int), number(Double), string(String), array([JSONValue]), object([String: JSONValue])
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let value = try? c.decode(Bool.self) { self = .bool(value) }
        else if let value = try? c.decode(Int.self) { self = .integer(value) }
        else if let value = try? c.decode(Double.self) { self = .number(value) }
        else if let value = try? c.decode(String.self) { self = .string(value) }
        else if let value = try? c.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let value): try c.encode(value)
        case .integer(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ value: String) { stringValue = value }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

/// Keys from a newer version (or a typo made outside aelab). They are preserved, never acted on.
public typealias UnknownKeys = [String: JSONValue]
extension UnknownKeys {
    /// `id` is derived from the name; it and retired keys are dropped.
    init<Known: CodingKey & CaseIterable>(from decoder: any Decoder, besides: Known.Type, retired: Set<String> = []) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let known = Set(Known.allCases.map(\.stringValue)).union(retired).union(["id"])
        self = [:]
        for key in c.allKeys where !known.contains(key.stringValue) { self[key.stringValue] = try c.decode(JSONValue.self, forKey: key) }
    }
    func encodeKeys(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        for (key, value) in self { try c.encode(value, forKey: AnyKey(key)) }
    }
}

extension Configuration {
    /// Paths such as `hosts.font`, without entry names so renaming an entry does not make its keys look new.
    public var unknownKeys: Set<String> {
        var result = Set(unknown.keys)
        func add(_ path: String, _ keys: UnknownKeys) { result.formUnion(keys.keys.map { "\(path).\($0)" }) }
        for tool in tools { add("tools", tool.unknown) }
        for host in hosts {
            add("hosts", host.unknown)
            for project in host.projects { add("hosts.projects", project.unknown) }
            for service in host.services { add("hosts.services", service.unknown) }
        }
        return result
    }
    /// New unknown keys are probably typos; those already saved may belong to a newer version.
    func rejectNewUnknownKeys(saved: Configuration?) throws {
        let added = unknownKeys.subtracting(saved?.unknownKeys ?? [])
        guard added.isEmpty else { throw AEError("Unknown configuration keys: \(added.sorted().joined(separator: ", "))") }
    }
    public var unknownKeysNotice: String? {
        unknownKeys.isEmpty ? nil : "Configuration keys kept but not used by this version: \(unknownKeys.sorted().joined(separator: ", "))"
    }
}
