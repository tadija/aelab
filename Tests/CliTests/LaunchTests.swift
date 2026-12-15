import Foundation
import Testing
import Core
@testable import Cli

@Test func launchOptionsSelectTheCorrectHomeAndValidateRoleSpecificFlags() throws {
    let env = ["AELAB_HOME": "/tmp/custom lab", "AELAB_PORT": "1234"]
    let server = try LaunchOptions(kind: .server, arguments: ["--service", "--port", "4321"], home: nil, environment: env)
    #expect(server.home.path == "/tmp/custom lab"); #expect(server.port == "4321"); #expect(server.service)
    let daemon = try LaunchOptions(kind: .daemon, arguments: ["--endpoint", "https://host:1984", "--bind", "127.0.0.1"], home: nil, environment: env)
    #expect(daemon.home.path == "/tmp/custom lab/daemon"); #expect(daemon.endpoint == "https://host:1984")
    #expect(try LaunchOptions(kind: .daemon, arguments: [], home: "/tmp/explicit", environment: env).home.path == "/tmp/explicit")
    for args in [["--port", "0"], ["--port", "65536"], ["--port"], ["--home", ""], ["--service", "--service"], ["--endpoint", "https://host"]] {
        #expect(throws: (any Error).self) { try LaunchOptions(kind: .server, arguments: args, home: nil, environment: env) }
    }
    #expect(throws: (any Error).self) { try LaunchOptions(kind: .daemon, arguments: ["--port", "1234"], home: nil, environment: env) }
}
@Test func installedLaunchesFollowTheCurrentRelease() {
    #expect(LaunchCommand.binary("aelab", cli: URL(fileURLWithPath: "/prefix/share/aelab/releases/uuid/bin/aelab")).path == "/prefix/share/aelab/current/bin/aelab")
    #expect(LaunchCommand.binary("aelab", cli: URL(fileURLWithPath: "/repo/.build/debug/aelab")).path == "/repo/.build/debug/aelab")
}

@Test func homebrewServicesFollowOptAcrossKegRemoval() throws {
    let fm = FileManager.default
    let prefix = fm.temporaryDirectory.appendingPathComponent("aelab brew " + UUID().uuidString).resolvingSymlinksInPath()
    defer { try? fm.removeItem(at: prefix) }
    let old = prefix.appendingPathComponent("Cellar/aelab/0.2.1/libexec/bin/aelab")
    let new = prefix.appendingPathComponent("Cellar/aelab/0.2.2/libexec/bin/aelab")
    for binary in [old, new] {
        try fm.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(binary.path.utf8).write(to: binary)
    }
    let opt = prefix.appendingPathComponent("opt/aelab")
    try fm.createDirectory(at: opt.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.createSymbolicLink(at: opt, withDestinationURL: prefix.appendingPathComponent("Cellar/aelab/0.2.1"))
    let executable = LaunchCommand.binary("aelab", cli: old)
    #expect(executable.path == opt.appendingPathComponent("libexec/bin/aelab").path)
    let assets = executable.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("public")
    #expect(assets.path == opt.appendingPathComponent("libexec/public").path)
    for kind in [UserService.Kind.server, .daemon] {
        let service = UserService(kind: kind, executable: executable, environment: ["AELAB_PUBLIC": assets.path], home: prefix)
        let unit = String(decoding: try service.definition(macos: false), as: UTF8.self)
        #expect(unit.contains(executable.path)); #expect(!unit.contains("Cellar"))
        let plist = try PropertyListSerialization.propertyList(from: service.definition(macos: true), format: nil) as! [String: Any]
        #expect((plist["ProgramArguments"] as? [String])?.first == executable.path)
    }
    // A different keg at opt must not redirect an already running old executable.
    try fm.removeItem(at: opt)
    try fm.createSymbolicLink(at: opt, withDestinationURL: prefix.appendingPathComponent("Cellar/aelab/0.2.2"))
    #expect(LaunchCommand.binary("aelab", cli: old).path == old.path)
    try fm.removeItem(at: prefix.appendingPathComponent("Cellar/aelab/0.2.1"))
    #expect(executable.resolvingSymlinksInPath().path == new.path)
    #expect(try Data(contentsOf: executable) == Data(new.path.utf8))
    #expect(LaunchCommand.binary("aelab", cli: new).path == executable.path)
}
