import Foundation
import Testing
@testable import Core

@Test func auditRotationIsBoundedPrivateAndConcurrent() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let log = AuditLog(directory: directory, maximumBytes: 256, archives: 3)
    try await withThrowingTaskGroup(of: Void.self) { group in
        for index in 0..<100 {
            group.addTask { try log.append(Data("{\"entry\":\(index)}\n".utf8)) }
        }
        try await group.waitForAll()
    }
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    #expect(files.count == 5) // active, three archives, stable lock
    var entries = Set<Int>()
    for file in files {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let data = try Data(contentsOf: file)
        #expect(data.count <= 256)
        if file.lastPathComponent == "audit.lock" { continue }
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let value = try JSONDecoder().decode([String: Int].self, from: Data(line.utf8))["entry"]!
            #expect(entries.insert(value).inserted)
        }
    }
    #expect(!entries.isEmpty)
}

@Test func auditFailureDistinguishesAdmissionFromCompletionAndRefusesSymlinks() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try ConfigStore(home: home)
    let target = home.appendingPathComponent("untouched")
    try Data("sentinel".utf8).write(to: target)
    try FileManager.default.createSymbolicLink(at: home.appendingPathComponent("state/audit.log"), withDestinationURL: target)
    await #expect(throws: AEError.self) { try await store.audit("restart", host: "test", target: "service", outcome: "requested") }
    await #expect(throws: AuditCompletionFailure.self) { try await store.audit("restart", host: "test", target: "service", outcome: "success") }
    #expect(try String(contentsOf: target, encoding: .utf8) == "sentinel")
}

@Test func concurrentAuditWritersDoNotLoseEntriesBeforeRetention() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await withThrowingTaskGroup(of: Void.self) { group in
        for index in 0..<100 {
            group.addTask {
                // Separate owners/open descriptors coordinate through the stable file lock.
                try AuditLog(directory: directory).append(Data("\(index)\n".utf8))
            }
        }
        try await group.waitForAll()
    }
    let lines = try String(contentsOf: directory.appendingPathComponent("audit.log"), encoding: .utf8).split(separator: "\n")
    #expect(lines.count == 100)
    #expect(Set(lines.compactMap { Int($0) }) == Set(0..<100))
}
