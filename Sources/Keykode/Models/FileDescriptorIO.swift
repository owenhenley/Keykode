import Darwin
import Foundation

enum FileDescriptorIO {
    static func openReadOnly(at path: String) throws -> Int32 {
        let descriptor = path.withCString { Darwin.open($0, O_RDONLY) }
        guard descriptor >= 0 else {
            throw ioError(path: path, operation: "open")
        }
        return descriptor
    }

    static func openForWriting(at path: String, permissions: mode_t = mode_t(0o644)) throws -> Int32 {
        let descriptor = path.withCString {
            Darwin.open($0, O_WRONLY | O_CREAT | O_TRUNC, permissions)
        }
        guard descriptor >= 0 else {
            throw ioError(path: path, operation: "open")
        }
        return descriptor
    }

    static func disableCache(on descriptor: Int32, path: String) throws {
        guard Darwin.fcntl(descriptor, F_NOCACHE, 1) == 0 else {
            throw ioError(path: path, operation: "fcntl(F_NOCACHE)")
        }
    }

    static func synchronize(_ descriptor: Int32, path: String) throws {
        if Darwin.fcntl(descriptor, F_FULLFSYNC) < 0, Darwin.fsync(descriptor) < 0 {
            throw ioError(path: path, operation: "fsync")
        }
    }

    static func fileSize(of descriptor: Int32, path: String) throws -> Int64 {
        var status = stat()
        guard Darwin.fstat(descriptor, &status) == 0 else {
            throw ioError(path: path, operation: "fstat")
        }
        return Int64(status.st_size)
    }

    static func read(
        from descriptor: Int32,
        into buffer: UnsafeMutableRawPointer,
        capacity: Int,
        path: String
    ) throws -> Int {
        while true {
            let count = Darwin.read(descriptor, buffer, capacity)
            if count >= 0 {
                return count
            }
            if errno != EINTR {
                throw ioError(path: path, operation: "read")
            }
        }
    }

    static func write(
        _ buffer: UnsafeMutableRawPointer,
        count: Int,
        to descriptor: Int32,
        path: String
    ) throws {
        var written = 0
        while written < count {
            let result = Darwin.write(
                descriptor,
                buffer.advanced(by: written),
                count - written
            )
            if result > 0 {
                written += result
            } else if result < 0, errno == EINTR {
                continue
            } else if result < 0 {
                throw ioError(path: path, operation: "write")
            } else {
                throw TransferError.ioError(
                    path: path,
                    operation: "write",
                    reason: "No data was written."
                )
            }
        }
    }

    static func close(_ descriptor: inout Int32, path: String) throws {
        guard descriptor >= 0 else { return }
        let activeDescriptor = descriptor
        descriptor = -1
        guard Darwin.close(activeDescriptor) == 0 else {
            throw ioError(path: path, operation: "close")
        }
    }

    static func closeQuietly(_ descriptor: Int32) {
        _ = Darwin.close(descriptor)
    }

    static func unlink(_ path: String) {
        path.withCString { _ = Darwin.unlink($0) }
    }

    static func rename(from sourcePath: String, to destinationPath: String) throws {
        let result = sourcePath.withCString { source in
            destinationPath.withCString { destination in
                Darwin.rename(source, destination)
            }
        }
        guard result == 0 else {
            throw ioError(path: destinationPath, operation: "rename")
        }
    }

    static func ioError(path: String, operation: String) -> TransferError {
        let errorCode = errno
        return .ioError(
            path: path,
            operation: operation,
            reason: String(cString: Darwin.strerror(errorCode))
        )
    }
}
