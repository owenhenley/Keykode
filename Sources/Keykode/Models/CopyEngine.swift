import Darwin
import Dispatch
import Foundation

struct CopyEngine: Sendable {
    typealias WriteOperation = @Sendable (
        UnsafeMutableRawPointer,
        Int,
        Int32,
        String
    ) throws -> Void

    var chunkSize: Int = 8 * 1024 * 1024
    var mode: VerificationMode = .source
    var afterCopyHook: (@Sendable (_ source: URL, _ temporaryDestinations: [URL]) throws -> Void)? = nil
    private let writeOperation: WriteOperation

    init(
        chunkSize: Int = 8 * 1024 * 1024,
        mode: VerificationMode = .source,
        afterCopyHook: (@Sendable (_ source: URL, _ temporaryDestinations: [URL]) throws -> Void)? = nil,
        writeOperation: @escaping WriteOperation = { buffer, count, descriptor, path in
            try FileDescriptorIO.write(buffer, count: count, to: descriptor, path: path)
        }
    ) {
        self.chunkSize = chunkSize
        self.mode = mode
        self.afterCopyHook = afterCopyHook
        self.writeOperation = writeOperation
    }

    func copyAndVerify(
        source: URL,
        destinations: [URL],
        verificationStarted: @Sendable () -> Void = {},
        isCancelled: @escaping @Sendable () -> Bool = { false },
        progress: @escaping @Sendable (CopyProgress) -> Void
    ) throws -> UInt64 {
        try validateCopyRequest(source: source, destinations: destinations)
        let session = try CopySession.open(
            source: source,
            destinations: destinations,
            chunkSize: chunkSize
        )
        defer { session.cleanup() }

        let (firstHash, copiedBytes) = try copyBytes(
            source: source,
            session: session,
            isCancelled: isCancelled,
            progress: progress
        )
        try Self.checkCancellation(isCancelled)
        verificationStarted()
        try session.synchronizeAndValidateSize(copiedBytes)
        try session.closeSource()
        try afterCopyHook?(source, session.temporaryURLs)
        try Self.checkCancellation(isCancelled)
        try verifyCopiedData(
            source: source,
            session: session,
            expectedHash: firstHash,
            copiedBytes: copiedBytes,
            isCancelled: isCancelled,
            progress: progress
        )
        try Self.checkCancellation(isCancelled)
        try commit(session, source: source)
        return firstHash
    }

    private static func checkCancellation(_ isCancelled: @Sendable () -> Bool) throws {
        if isCancelled() {
            throw TransferError.cancelled
        }
    }

    private func validateCopyRequest(source: URL, destinations: [URL]) throws {
        guard chunkSize > 0 else {
            throw TransferError.ioError(
                path: source.path,
                operation: "allocate buffer",
                reason: "The chunk size must be greater than zero."
            )
        }
        guard !destinations.isEmpty else {
            throw TransferError.ioError(
                path: source.path,
                operation: "copy",
                reason: "No destinations were provided."
            )
        }
    }

    private func copyBytes(
        source: URL,
        session: CopySession,
        isCancelled: @Sendable () -> Bool,
        progress: @escaping @Sendable (CopyProgress) -> Void
    ) throws -> (hash: UInt64, bytes: Int64) {
        let copyHash = try XXHash64Stream(path: source.path)
        let temporaryURLs = session.temporaryURLs
        var copiedBytes: Int64 = 0
        while true {
            try Self.checkCancellation(isCancelled)
            let count = try FileDescriptorIO.read(
                from: session.sourceDescriptor,
                into: session.buffer,
                capacity: chunkSize,
                path: source.path
            )
            guard count > 0 else { break }

            copyHash.update(UnsafeRawBufferPointer(start: session.buffer, count: count))
            let writeFailure = FirstCopyFailure()
            let sharedBuffer = ConcurrentReadBuffer(pointer: session.buffer)
            let outputDescriptors = session.destinationDescriptors
            let outputPaths = temporaryURLs.map(\.path)
            DispatchQueue.concurrentPerform(iterations: session.destinations.count) { index in
                do {
                    try writeOperation(
                        sharedBuffer.pointer,
                        count,
                        outputDescriptors[index],
                        outputPaths[index]
                    )
                } catch let error as TransferError {
                    writeFailure.record(error)
                } catch {
                    writeFailure.record(
                        .ioError(
                            path: temporaryURLs[index].path,
                            operation: "write",
                            reason: error.localizedDescription
                        )
                    )
                }
            }
            if let error = writeFailure.take() {
                throw error
            }
            copiedBytes += Int64(count)
            progress(.wrote(bytes: Int64(count)))
        }
        return (copyHash.digest(), copiedBytes)
    }

    private func verifyCopiedData(
        source: URL,
        session: CopySession,
        expectedHash: UInt64,
        copiedBytes: Int64,
        isCancelled: @escaping @Sendable () -> Bool,
        progress: @escaping @Sendable (CopyProgress) -> Void
    ) throws {
        switch mode {
        case .transfer:
            progress(.verified(bytes: copiedBytes, destination: nil))
        case .source, .sourceAndDestination:
            let secondHash = try Self.hashSource(
                source,
                buffer: session.buffer,
                chunkSize: chunkSize,
                isCancelled: isCancelled,
                progress: mode == .source ? progress : nil
            )
            guard expectedHash == secondHash else {
                throw TransferError.sourceRereadMismatch(
                    path: source.path,
                    first: expectedHash,
                    second: secondHash
                )
            }
            if mode == .sourceAndDestination {
                try Self.verifyDestinations(
                    temporaryURLs: session.temporaryURLs,
                    finalURLs: session.destinations,
                    expectedHash: expectedHash,
                    chunkSize: chunkSize,
                    isCancelled: isCancelled,
                    progress: progress
                )
            }
        }
    }

    private func commit(_ session: CopySession, source: URL) throws {
        for index in session.destinations.indices {
            guard session.temporaryFilesCreated[index] else { continue }
            let finalPath = session.destinations[index].path
            var status = stat()
            let result = finalPath.withCString { Darwin.lstat($0, &status) }
            if result == 0, (status.st_mode & S_IFMT) == S_IFDIR {
                try FileDescriptorIO.rename(from: session.temporaryURLs[index].path, to: finalPath)
                session.temporaryFilesCreated[index] = false
            } else if result < 0, errno != ENOENT {
                throw FileDescriptorIO.ioError(path: finalPath, operation: "lstat")
            }
        }

        for index in session.destinations.indices {
            guard session.temporaryFilesCreated[index] else { continue }
            let finalPath = session.destinations[index].path
            try FileDescriptorIO.rename(from: session.temporaryURLs[index].path, to: finalPath)
            session.temporaryFilesCreated[index] = false
            try Self.preserveDates(from: source, to: session.destinations[index])
        }
    }

    private static func hashSource(
        _ source: URL,
        buffer: UnsafeMutableRawPointer,
        chunkSize: Int,
        isCancelled: @Sendable () -> Bool,
        progress: (@Sendable (CopyProgress) -> Void)?
    ) throws -> UInt64 {
        let descriptor = try FileDescriptorIO.openReadOnly(at: source.path)
        var activeDescriptor = descriptor
        defer {
            if activeDescriptor >= 0 {
                FileDescriptorIO.closeQuietly(activeDescriptor)
            }
        }
        try FileDescriptorIO.disableCache(on: activeDescriptor, path: source.path)

        let hash = try XXHash64Stream(path: source.path)
        while true {
            try checkCancellation(isCancelled)
            let count = try FileDescriptorIO.read(
                from: activeDescriptor,
                into: buffer,
                capacity: chunkSize,
                path: source.path
            )
            guard count > 0 else { break }
            hash.update(UnsafeRawBufferPointer(start: buffer, count: count))
            progress?(.verified(bytes: Int64(count), destination: nil))
        }
        try FileDescriptorIO.close(&activeDescriptor, path: source.path)
        return hash.digest()
    }

    private static func verifyDestinations(
        temporaryURLs: [URL],
        finalURLs: [URL],
        expectedHash: UInt64,
        chunkSize: Int,
        isCancelled: @escaping @Sendable () -> Bool,
        progress: @Sendable (CopyProgress) -> Void
    ) throws {
        let failure = FirstCopyFailure()
        DispatchQueue.concurrentPerform(iterations: temporaryURLs.count) { index in
            do {
                let actualHash = try hashFile(
                    at: temporaryURLs[index],
                    chunkSize: chunkSize,
                    isCancelled: isCancelled
                ) { bytes in
                    progress(.verified(bytes: bytes, destination: index))
                }
                guard actualHash == expectedHash else {
                    throw TransferError.destinationChecksumMismatch(
                        path: finalURLs[index].path,
                        expected: expectedHash,
                        actual: actualHash
                    )
                }
            } catch let error as TransferError {
                failure.record(error)
            } catch {
                failure.record(
                    .ioError(
                        path: temporaryURLs[index].path,
                        operation: "read",
                        reason: error.localizedDescription
                    )
                )
            }
        }
        if let error = failure.take() {
            throw error
        }
    }

    private static func hashFile(
        at url: URL,
        chunkSize: Int,
        isCancelled: @Sendable () -> Bool,
        progress: @Sendable (Int64) -> Void
    ) throws -> UInt64 {
        let path = url.path
        let descriptor = try FileDescriptorIO.openReadOnly(at: path)
        var activeDescriptor = descriptor
        defer {
            if activeDescriptor >= 0 {
                FileDescriptorIO.closeQuietly(activeDescriptor)
            }
        }
        try FileDescriptorIO.disableCache(on: activeDescriptor, path: path)

        var allocatedBuffer: UnsafeMutableRawPointer?
        let allocationResult = posix_memalign(&allocatedBuffer, 4096, chunkSize)
        guard allocationResult == 0, let buffer = allocatedBuffer else {
            throw TransferError.ioError(
                path: path,
                operation: "allocate buffer",
                reason: String(cString: Darwin.strerror(allocationResult))
            )
        }
        defer { free(buffer) }

        let hash = try XXHash64Stream(path: path)
        while true {
            try checkCancellation(isCancelled)
            let count = try FileDescriptorIO.read(
                from: activeDescriptor,
                into: buffer,
                capacity: chunkSize,
                path: path
            )
            guard count > 0 else { break }
            hash.update(UnsafeRawBufferPointer(start: buffer, count: count))
            progress(Int64(count))
        }
        try FileDescriptorIO.close(&activeDescriptor, path: path)
        return hash.digest()
    }

    private static func preserveDates(from source: URL, to destination: URL) throws {
        let sourceAttributes: [FileAttributeKey: Any]
        do {
            sourceAttributes = try FileManager.default.attributesOfItem(atPath: source.path)
        } catch {
            throw TransferError.ioError(
                path: source.path,
                operation: "read file dates",
                reason: error.localizedDescription
            )
        }

        guard let modificationDate = sourceAttributes[.modificationDate] as? Date else {
            return
        }

        var destinationAttributes: [FileAttributeKey: Any] = [.modificationDate: modificationDate]
        if let creationDate = sourceAttributes[.creationDate] as? Date {
            destinationAttributes[.creationDate] = creationDate
        }

        do {
            try FileManager.default.setAttributes(destinationAttributes, ofItemAtPath: destination.path)
        } catch {
            guard destinationAttributes[.creationDate] != nil else {
                throw TransferError.ioError(
                    path: destination.path,
                    operation: "preserve modification date",
                    reason: error.localizedDescription
                )
            }

            do {
                try FileManager.default.setAttributes(
                    [.modificationDate: modificationDate],
                    ofItemAtPath: destination.path
                )
            } catch {
                throw TransferError.ioError(
                    path: destination.path,
                    operation: "preserve modification date",
                    reason: error.localizedDescription
                )
            }
        }
    }

}

enum CopyProgress: Sendable {
    case wrote(bytes: Int64)
    case verified(bytes: Int64, destination: Int?)
}

private final class FirstCopyFailure: @unchecked Sendable {
    private let lock = NSLock()
    private var error: TransferError?

    func record(_ error: TransferError) {
        lock.lock()
        defer { lock.unlock() }
        if self.error == nil {
            self.error = error
        }
    }

    func take() -> TransferError? {
        lock.lock()
        defer { lock.unlock() }
        return error
    }
}

private struct ConcurrentReadBuffer: @unchecked Sendable {
    let pointer: UnsafeMutableRawPointer
}

private final class CopySession {
    let sourcePath: String
    let destinations: [URL]
    let temporaryURLs: [URL]
    let buffer: UnsafeMutableRawPointer
    var sourceDescriptor: Int32
    var destinationDescriptors: [Int32]
    var temporaryFilesCreated: [Bool]
    private var isCleaned = false

    private init(
        sourcePath: String,
        destinations: [URL],
        temporaryURLs: [URL],
        buffer: UnsafeMutableRawPointer,
        sourceDescriptor: Int32,
        destinationDescriptors: [Int32],
        temporaryFilesCreated: [Bool]
    ) {
        self.sourcePath = sourcePath
        self.destinations = destinations
        self.temporaryURLs = temporaryURLs
        self.buffer = buffer
        self.sourceDescriptor = sourceDescriptor
        self.destinationDescriptors = destinationDescriptors
        self.temporaryFilesCreated = temporaryFilesCreated
    }

    static func open(source: URL, destinations: [URL], chunkSize: Int) throws -> CopySession {
        var sourceDescriptor: Int32 = -1
        var destinationDescriptors = Array(repeating: Int32(-1), count: destinations.count)
        var temporaryFilesCreated = Array(repeating: false, count: destinations.count)
        var allocatedBuffer: UnsafeMutableRawPointer?

        do {
            sourceDescriptor = try FileDescriptorIO.openReadOnly(at: source.path)
            try FileDescriptorIO.disableCache(on: sourceDescriptor, path: source.path)
            let temporaryURLs = destinations.map { destination in
                let temporaryName = ".\(destination.lastPathComponent).keykode-partial"
                return destination.deletingLastPathComponent().appendingPathComponent(temporaryName)
            }

            let allocationResult = posix_memalign(&allocatedBuffer, 4096, chunkSize)
            guard allocationResult == 0, let buffer = allocatedBuffer else {
                throw TransferError.ioError(
                    path: source.path,
                    operation: "allocate buffer",
                    reason: String(cString: Darwin.strerror(allocationResult))
                )
            }

            for index in destinations.indices {
                let path = temporaryURLs[index].path
                destinationDescriptors[index] = try FileDescriptorIO.openForWriting(at: path)
                temporaryFilesCreated[index] = true
                try FileDescriptorIO.disableCache(
                    on: destinationDescriptors[index],
                    path: path
                )
            }

            return CopySession(
                sourcePath: source.path,
                destinations: destinations,
                temporaryURLs: temporaryURLs,
                buffer: buffer,
                sourceDescriptor: sourceDescriptor,
                destinationDescriptors: destinationDescriptors,
                temporaryFilesCreated: temporaryFilesCreated
            )
        } catch {
            for index in destinationDescriptors.indices {
                if destinationDescriptors[index] >= 0 {
                    FileDescriptorIO.closeQuietly(destinationDescriptors[index])
                }
                if temporaryFilesCreated[index] {
                    let temporaryName = ".\(destinations[index].lastPathComponent).keykode-partial"
                    let temporaryURL = destinations[index]
                        .deletingLastPathComponent()
                        .appendingPathComponent(temporaryName)
                    FileDescriptorIO.unlink(temporaryURL.path)
                }
            }
            if sourceDescriptor >= 0 {
                FileDescriptorIO.closeQuietly(sourceDescriptor)
            }
            if let allocatedBuffer {
                free(allocatedBuffer)
            }
            throw error
        }
    }

    func synchronizeAndValidateSize(_ copiedBytes: Int64) throws {
        for index in destinations.indices {
            let path = temporaryURLs[index].path
            try FileDescriptorIO.synchronize(destinationDescriptors[index], path: path)
            let actualSize = try FileDescriptorIO.fileSize(
                of: destinationDescriptors[index],
                path: path
            )
            guard actualSize == copiedBytes else {
                throw TransferError.destinationSizeMismatch(
                    path: path,
                    expected: copiedBytes,
                    actual: actualSize
                )
            }
            try FileDescriptorIO.close(&destinationDescriptors[index], path: path)
        }
    }

    func closeSource() throws {
        try FileDescriptorIO.close(&sourceDescriptor, path: sourcePath)
    }

    func cleanup() {
        guard !isCleaned else { return }
        isCleaned = true
        for index in destinationDescriptors.indices {
            if destinationDescriptors[index] >= 0 {
                FileDescriptorIO.closeQuietly(destinationDescriptors[index])
            }
            if temporaryFilesCreated[index] {
                FileDescriptorIO.unlink(temporaryURLs[index].path)
            }
        }
        if sourceDescriptor >= 0 {
            FileDescriptorIO.closeQuietly(sourceDescriptor)
        }
        free(buffer)
    }

    deinit {
        cleanup()
    }
}
