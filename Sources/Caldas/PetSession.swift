import Foundation

// All installed copies use the same file in the user's app container. The kernel
// releases the lock on exit, including a crash. Never unlink a live lock file.
@MainActor
final class PetSession {
    private let descriptor: Int32
    private var listener: DispatchSourceFileSystemObject?

    init(directory: URL = .applicationSupportDirectory) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lock = directory.appending(path: "io.github.whoelsebutumar.caldas.session")
        let fd = open(lock.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1, info.st_uid == getuid() else {
            close(fd)
            throw POSIXError(.EINVAL)
        }
        descriptor = fd
    }

    deinit {
        if let listener { listener.cancel() } else { close(descriptor) }
    }

    func claim(replacing: Bool, reopen: @escaping @MainActor () -> Void) async throws -> Bool {
        // The updater checks that the new process is alive before asking the old
        // one to quit. Wait without creating a second menu or any pet panels.
        let deadline = ProcessInfo.processInfo.systemUptime + 12
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            if errno == EINTR { continue }
            guard errno == EWOULDBLOCK else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            guard replacing, ProcessInfo.processInfo.systemUptime < deadline else {
                // A write wakes the owner even when its pets and timer are hidden.
                var signal: UInt8 = 1
                _ = pwrite(descriptor, &signal, 1, 0)
                return false
            }
            try await Task.sleep(nanoseconds: 80_000_000)
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { reopen() }
        source.setCancelHandler { [descriptor] in close(descriptor) }
        listener = source
        source.resume()
        return true
    }
}
