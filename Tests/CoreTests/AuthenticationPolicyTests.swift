import Foundation
import Testing
@testable import Core

private final class PolicyClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date()
    func withLock<T>(_ body: (inout Date) -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body(&date)
    }
}

@Test func slidingSessionsHaveAnAbsoluteDeadline() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    _ = try ConfigStore(home: home)
    let clock = PolicyClock()
    let auth = Authentication(home: home, now: { clock.withLock { $0 } })
    try await auth.bootstrap("a long test password")
    let session = try await auth.login("a long test password")
    for _ in 0..<4 {
        clock.withLock { $0 += 20 * 24 * 3600 }
        let renewed = try await auth.renew(token: session.token)
        #expect(renewed.expires <= session.created.addingTimeInterval(Double(Authentication.absoluteLifetimeSeconds)))
    }
    clock.withLock { $0 += 10 * 24 * 3600 }
    await #expect(throws: (any Error).self) { _ = try await auth.renew(token: session.token) }
    clock.withLock { $0 += 1 }
    let fresh = try await auth.login("a long test password")
    clock.withLock { $0 += Double(Authentication.lifetimeSeconds) }
    await #expect(throws: (any Error).self) { _ = try await auth.authorize(token: fresh.token) }
}

@Test func concurrentLoginAndLockAttemptsShareABoundedGateAndLocalRecovery() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    _ = try ConfigStore(home: home)
    let clock = PolicyClock()
    let auth = Authentication(home: home, now: { clock.withLock { $0 } })
    try await auth.bootstrap("a long test password")
    let session = try await auth.login("a long test password")
    clock.withLock { $0 += 2 }
    let failures = await withTaskGroup(of: Bool.self) { group in
        for index in 0..<16 {
            group.addTask {
                do {
                    if index.isMultiple(of: 2) { _ = try await auth.login("wrong password") }
                    else { try await auth.verifySessionPassword(token: session.token, csrf: session.csrf, password: "wrong password") }
                    return false
                } catch { return true }
            }
        }
        var count = 0
        for await failed in group { if failed { count += 1 } }
        return count
    }
    #expect(failures == 16)
    #expect(try await auth.authorize(token: session.token).token == session.token)
    await #expect(throws: (any Error).self) { _ = try await auth.login("a long test password") }
    clock.withLock { $0 += 61 }
    _ = try await auth.login("a long test password")
    try await auth.reset("replacement test password")
    await #expect(throws: (any Error).self) { _ = try await auth.authorize(token: session.token) }
    _ = try await auth.login("replacement test password")
}

@Test func sessionCookieNameValidatesSafeTokens() throws {
    #expect(try Authentication.cookieName(nil) == "aelab")
    #expect(try Authentication.cookieName("aelab_dev") == "aelab_dev")
    #expect(try Authentication.cookieName("ae-1") == "ae-1")
    #expect(try Authentication.cookieName(String(repeating: "a", count: 64)) == String(repeating: "a", count: 64))
    for invalid in ["", "aelab;Path=/", "aelab=1", "aelab dev", "aelab\n", String(repeating: "a", count: 65)] {
        #expect(throws: (any Error).self) { _ = try Authentication.cookieName(invalid) }
    }
}

@Test func passwordRejectionsSayWhetherToRetypeOrWait() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    try FileManager.default.createDirectory(at: home.appendingPathComponent("state"), withIntermediateDirectories: true)
    let clock = Date(), auth = Authentication(home: home, now: { clock })
    try await auth.bootstrap("a long test password")
    await #expect(throws: PasswordRejection.wrongPassword) { _ = try await auth.login("wrong password") }
    // The right password is not checked during the wait either.
    await #expect(throws: PasswordRejection.tooManyAttempts(seconds: 2)) { _ = try await auth.login("a long test password") }
    #expect("\(PasswordRejection.tooManyAttempts(seconds: 1))" == "Too many attempts. Try again in 1 second")
}
