import Foundation
import CProcessSupport
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public struct CommandResult: Codable, Sendable {
    public let status: Int32
    public let output: String
    public let error: String
    public let truncated: Bool
    public var transport: HostTransport? = nil
    public var category: String {
        if status == 124 { return "timeout" }
        if status == 255 && transport != .local && transport != .daemon {
            if error.lowercased().contains("permission denied") { return "ssh-authentication-failed" }
            if error.lowercased().contains("host key verification failed") || error.contains("REMOTE HOST IDENTIFICATION HAS CHANGED") { return "ssh-host-key-failed" }
            return "ssh-failure"
        }
        if status == 127 { return "unsupported" }
        if error.lowercased().contains("permission denied") || error.lowercased().contains("authentication") || error.contains("password is required") { return "permission-denied" }
        return status == 0 ? "ok" : "command-failed"
    }
}
private final class Capture: @unchecked Sendable {
    let lock = NSLock(); var data = Data(); var truncated = false
    func add(_ bytes: Data) { lock.lock(); defer { lock.unlock() }; let remaining = max(0, 1_048_576 - data.count); data.append(bytes.prefix(remaining)); if bytes.count > remaining { truncated = true } }
}
private final class ProcessControl: @unchecked Sendable {
    private let lock = NSLock()
    private var pid: pid_t?
    private var status: Int32?
    private var cancelled = false
    private var finished = false
    func start(executable: String, arguments: [String], input: Int32, output: Int32, error: Int32) throws {
        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let envp = ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        guard !argv.dropLast().contains(nil), !envp.dropLast().contains(nil),
              !([executable] + arguments).contains(where: { $0.utf8.contains(0) }) else { throw AEError("Invalid process arguments or allocation failure") }
        lock.lock(); defer { lock.unlock() }
        if cancelled { throw CancellationError() }
        var child: pid_t = 0
        let result = aelab_spawn(executable, argv, envp, input, output, error, &child)
        guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: result) ?? .EIO) }
        pid = child
    }
    func running() throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let pid, status == nil else { return false }
        var exitStatus: Int32 = 0
        let result = aelab_wait(pid, 0, &exitStatus)
        if result == 0 { return true }
        guard result == pid else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .ECHILD) }
        status = exitStatus
        return false
    }
    func terminate(force: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        if let pid, status == nil { _ = kill(pid, force ? SIGKILL : SIGTERM) }
    }
    func waitUntilExit() throws -> Int32 {
        lock.lock(); defer { lock.unlock() }
        if let status { return status }
        guard let pid else { throw AEError("Process was not started") }
        var exitStatus: Int32 = 0
        guard aelab_wait(pid, 1, &exitStatus) == pid else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .ECHILD) }
        status = exitStatus
        return exitStatus
    }
    func cancel() {
        lock.lock(); defer { lock.unlock() }
        cancelled = true
        if let pid, status == nil { _ = kill(pid, SIGTERM) }
    }
    func finish() { lock.lock(); finished = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    var isFinished: Bool { lock.lock(); defer { lock.unlock() }; return finished }
}
/// Bounded process output, timeout, cancellation, and no shell on the central host.
public enum ProcessRunner {
    public static func run(executable: String, arguments: [String], timeout: TimeInterval = 15, inputFile: URL? = nil) async throws -> CommandResult {
        try Task.checkCancellation()
        let out = Pipe(); let err = Pipe(); let stdout = Capture(); let stderr = Capture()
        let control = ProcessControl()
        let input = try FileHandle(forReadingFrom: inputFile ?? URL(fileURLWithPath: "/dev/null"))
        defer {
            try? input.close()
            for pipe in [out, err] { try? pipe.fileHandleForReading.close(); try? pipe.fileHandleForWriting.close() }
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global().async {
                    let readers = DispatchGroup()
                    do {
                        // Reap the direct child ourselves. Linux Foundation Process tracks an
                        // inherited notification socket and can wait for grandchildren to exit.
                        try control.start(executable: executable, arguments: arguments,
                                          input: input.fileDescriptor,
                                          output: out.fileHandleForWriting.fileDescriptor, error: err.fileHandleForWriting.fileDescriptor)
                        try? out.fileHandleForWriting.close(); try? err.fileHandleForWriting.close()
                        for (pipe, capture) in [(out, stdout), (err, stderr)] {
                            readers.enter(); DispatchQueue.global().async {
                                let fd = pipe.fileHandleForReading.fileDescriptor
                                var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                                while true {
                                    let ready = poll(&descriptor, 1, 50)
                                    if ready == 0 { if control.isFinished { break }; continue }
                                    if ready < 0 { if errno == EINTR { continue }; break }
                                    var bytes = [UInt8](repeating: 0, count: 16384)
                                    let count = read(fd, &bytes, bytes.count)
                                    if count <= 0 { break }; capture.add(Data(bytes.prefix(count)))
                                }
                                readers.leave()
                            }
                        }
                        let deadline = ProcessInfo.processInfo.systemUptime + timeout
                        var timedOut = false
                        while try control.running() {
                            if control.isCancelled || ProcessInfo.processInfo.systemUptime >= deadline { timedOut = !control.isCancelled; control.terminate(); break }; Thread.sleep(forTimeInterval: 0.025)
                        }
                        if timedOut || control.isCancelled { Thread.sleep(forTimeInterval: 0.1); if try control.running() { control.terminate(force: true) } }
                        let status = try control.waitUntilExit(); control.finish(); readers.wait()
                        if control.isCancelled { continuation.resume(throwing: CancellationError()); return }
                        continuation.resume(returning: CommandResult(status: timedOut ? 124 : status, output: String(decoding: stdout.data, as: UTF8.self), error: String(decoding: stderr.data, as: UTF8.self), truncated: stdout.truncated || stderr.truncated))
                    } catch { control.finish(); readers.wait(); continuation.resume(throwing: error) }
                }
            }
        } onCancel: { control.cancel() }
    }
}
public actor ConnectionLimiter {
    private var active = 0
    public init() {}
    public func acquire() async throws {
        while active >= 8 { try await Task.sleep(for: .milliseconds(25)) }; try Task.checkCancellation(); active += 1
    }
    public func release() { active -= 1 }
}
public struct SSH: Sendable {
    public let limiter: ConnectionLimiter
    public let configFile: String?
    public init(configFile: String? = ProcessInfo.processInfo.environment["AELAB_SSH_CONFIG"]) { limiter = ConnectionLimiter(); self.configFile = configFile }
    public func arguments(_ host: Host, tty: Bool = false) -> [String] {
        var args = (configFile.map { ["-F", $0] } ?? []) + ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes", "-o", "ConnectTimeout=8", "-o", "ConnectionAttempts=1", "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=2", "-o", "ForwardAgent=no", "-o", "ClearAllForwardings=yes", "-o", "PermitLocalCommand=no", "-o", "RemoteCommand=none"]
        if let port = host.port { args += ["-p", String(port)] }; if tty { args.append("-tt") }
        args += ["--", host.destination]; return args
    }
    public func execute(_ host: Host, script: String, timeout: TimeInterval = 15, inputFile: URL? = nil) async throws -> CommandResult {
        try await limiter.acquire()
        do { let result = try await ProcessRunner.run(executable: "/usr/bin/ssh", arguments: arguments(host) + [host.executionScript(script)], timeout: timeout, inputFile: inputFile); await limiter.release(); return result }
        catch { await limiter.release(); throw error }
    }
    public func run(_ host: Host, args: [String], timeout: TimeInterval = 15) async throws -> CommandResult { try await execute(host, script: command(args), timeout: timeout) }
}
