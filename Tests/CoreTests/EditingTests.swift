import Foundation
import Testing
@testable import Core

@Test func hostIdentityDetectsNativeNamesAndPlatforms() {
    #expect(HostIdentity.parse("Darwin aeMini 25.0.0").hostname == "aeMini")
    #expect(HostIdentity.parse("Darwin aeMini 25.0.0").platform == "macos")
    #expect(HostIdentity.parse("Linux ubuntu-4gb-hel1-app 6.8.0").platform == "linux")
    #expect(HostIdentity.parse("Linux workstation 5.15.0-microsoft-standard-WSL2").platform == "wsl")
}
@Test func projectDirectoryCreationIsExplicitIdempotentAndQuoted() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try ConfigStore(home: home); try await store.initialize()
    let path = home.appendingPathComponent("project ' $(touch should-not-run)/nested").path
    let project = Project(name: "app", directory: path)
    let operations = Operations(store: store)
    try await operations.prepareProject(host: "localhost", project: project)
    try await operations.prepareProject(host: "localhost", project: project)
    #expect(FileManager.default.fileExists(atPath: path))
    #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent("should-not-run").path))
    await #expect(throws: (any Error).self) { try await operations.prepareProject(host: "unknown", project: project) }
}

@Test func projectConfigUsesDirKey() throws {
    let project = try JSONDecoder().decode(Project.self, from: Data(#"{"name":"app","dir":"/srv/app"}"#.utf8))
    #expect(project.directory == "/srv/app")
    let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(project)) as! [String: String]
    #expect(encoded["dir"] == "/srv/app")
    #expect(encoded["directory"] == nil)
    #expect(throws: (any Error).self) {
        _ = try JSONDecoder().decode(Project.self, from: Data(#"{"name":"app","directory":"/srv/app"}"#.utf8))
    }
}

@Test func keysFromNewerVersionsSurviveSavesWhileTyposAreRefused() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try ConfigStore(home: home)
    let file = home.appendingPathComponent("config/aelab.json")
    let newer = #"{"version":1,"later":{"a":[1,2.5,null,true]},"tools":[{"name":"t","executable":"t","arguments":[],"color":"red"}],"hosts":[{"name":"a","transport":"local","shape":"round","projects":[{"name":"p","dir":"/p","icon":"x"}],"services":[{"name":"s","provider":"systemd","target":"s","group":3}]}]}"#
    try Data(newer.utf8).write(to: file)
    var snapshot = try await store.read()
    #expect(snapshot.config.unknownKeys == ["later", "tools.color", "hosts.shape", "hosts.projects.icon", "hosts.services.group"])
    snapshot.config.hosts[0].name = "renamed"
    try await store.write(snapshot.config, expected: snapshot.revision)
    let saved = try await store.read(), host = saved.config.hosts[0]
    #expect(host.name == "renamed" && host.unknown == ["shape": .string("round")] && host.projects[0].unknown == ["icon": .string("x")] && host.services[0].unknown == ["group": .integer(3)])
    #expect(saved.config.tools[0].unknown == ["color": .string("red")])
    #expect(saved.config.unknown == ["later": .object(["a": .array([.integer(1), .number(2.5), .null, .bool(true)])])])

    let document = try await store.readDocument()
    try await store.writeDocument(ConfigDocument(content: document.content.replacingOccurrences(of: "round", with: "square"), revision: document.revision))
    let edited = try await store.readDocument()
    await #expect(throws: (any Error).self) { try await store.writeDocument(ConfigDocument(content: edited.content.replacingOccurrences(of: "\"shape\"", with: "\"shap\""), revision: edited.revision)) }
    var typo = try await store.read(); typo.config.hosts[0].unknown["fnt"] = .string("Mono")
    let changed = typo
    await #expect(throws: (any Error).self) { try await store.write(changed.config, expected: changed.revision) }
    #expect(try await store.readDocument().content == edited.content)
}
