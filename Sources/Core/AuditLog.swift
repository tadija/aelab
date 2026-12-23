import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

/// The action reached its completion-audit step. Retrying may duplicate its side effects.
public struct AuditCompletionFailure: Error, CustomStringConvertible, Sendable {
    public let description = "Action may have executed, but its audit record could not be saved. Inspect the target state before retrying."
    public init() {}
}

struct AuditLog {
    let directory: URL
    var maximumBytes = 1_048_576
    var archives = 4

    func append(_ data: Data) throws {
        guard data.count <= maximumBytes, archives > 0 else { throw AEError("Audit entry exceeds retention limit") }
        // Lock a stable inode, not audit.log: rotation changes the latter's inode.
        let lock = try openPrivate(directory.appendingPathComponent("audit.lock"), flags: O_RDWR | O_CREAT)
        defer { _ = close(lock) }
        while flock(lock, LOCK_EX) != 0 {
            if errno == EINTR { continue }
            throw AEError("Cannot lock audit log")
        }
        defer { _ = flock(lock, LOCK_UN) }
        let current = directory.appendingPathComponent("audit.log")
        var fd = try openPrivate(current, flags: O_WRONLY | O_CREAT | O_APPEND)
        defer { _ = close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw AEError("Cannot inspect audit log") }
        if Int64(info.st_size) + Int64(data.count) > Int64(maximumBytes) {
            let oldest = directory.appendingPathComponent("audit.log.\(archives)")
            if unlink(oldest.path) != 0 && errno != ENOENT { throw AEError("Cannot prune audit archive") }
            if archives > 1 {
                for index in stride(from: archives - 1, through: 1, by: -1) {
                    let source = directory.appendingPathComponent("audit.log.\(index)")
                    let destination = directory.appendingPathComponent("audit.log.\(index + 1)")
                    if rename(source.path, destination.path) != 0 && errno != ENOENT { throw AEError("Cannot rotate audit archive") }
                }
            }
            guard rename(current.path, directory.appendingPathComponent("audit.log.1").path) == 0 else { throw AEError("Cannot rotate audit log") }
            _ = close(fd)
            fd = -1
            fd = try openPrivate(current, flags: O_WRONLY | O_CREAT | O_APPEND)
        }
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var offset = 0
            while offset < bytes.count {
                #if os(Linux)
                let count = Glibc.write(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                #else
                let count = Darwin.write(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                #endif
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw AEError("Cannot write audit log") }
                offset += count
            }
        }
    }

    private func openPrivate(_ url: URL, flags: Int32) throws -> Int32 {
        let fd = open(url.path, flags | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, mode_t(0o600))
        guard fd >= 0 else { throw AEError("Cannot open audit file") }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1, fchmod(fd, 0o600) == 0 else {
            _ = close(fd)
            throw AEError("Audit files must be private regular files")
        }
        return fd
    }
}
