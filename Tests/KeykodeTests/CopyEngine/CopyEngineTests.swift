import Foundation
import Testing
@testable import Keykode

@Suite
struct CopyEngineTests {
    @Test func copiesToOneAndThreeDestinations() throws {
        for destinationCount in [1, 3] {
            let temporaryDirectory = try TemporaryDirectory()
            defer { temporaryDirectory.remove() }

            let source = temporaryDirectory.url.appendingPathComponent("source.bin")
            let data = testData(count: 31_337)
            try data.write(to: source)
            let destinations = try (0..<destinationCount).map { index -> URL in
                let directory = temporaryDirectory.url.appendingPathComponent("destination-\(index)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                return directory.appendingPathComponent("source.bin")
            }
            let capture = CopyProgressCapture()

            let hash = try CopyEngine(chunkSize: 4_096).copyAndVerify(
                source: source,
                destinations: destinations,
                progress: capture.record
            )

            #expect(hash == XXHash64.hash(data))
            for (index, destination) in destinations.enumerated() {
                #expect(try Data(contentsOf: destination) == data)
                #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                #expect(capture.verifiedBytes(destination: index) == Int64(data.count))
            }
            #expect(capture.wroteBytes == Int64(data.count))
        }
    }

    @Test func handlesChunkBoundarySizesAndReportsProgressDeltas() throws {
        let sizes = [0, 1, 4_095, 4_096, 4_097, 3 * 4_096 + 17]
        for mode in VerificationMode.allCases {
            for size in sizes {
                let temporaryDirectory = try TemporaryDirectory()
                defer { temporaryDirectory.remove() }

                let source = temporaryDirectory.url.appendingPathComponent("source-\(size).bin")
                let data = testData(count: size)
                try data.write(to: source)
                let destinations = try (0..<2).map { index -> URL in
                    let directory = temporaryDirectory.url.appendingPathComponent("destination-\(index)")
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    return directory.appendingPathComponent(source.lastPathComponent)
                }
                let capture = CopyProgressCapture()
                var engine = CopyEngine(chunkSize: 4_096)
                engine.mode = mode

                let hash = try engine.copyAndVerify(
                    source: source,
                    destinations: destinations,
                    progress: capture.record
                )

                #expect(hash == XXHash64.hash(data))
                for (index, destination) in destinations.enumerated() {
                    #expect(try Data(contentsOf: destination) == data)
                    #expect(capture.verifiedBytes(destination: index) == Int64(size))
                    #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                }
                #expect(capture.wroteBytes == Int64(size))
                let verificationEvents = capture.verifiedEvents
                switch mode {
                case .transfer:
                    #expect(verificationEvents.count == 1)
                    let event = try #require(verificationEvents.first)
                    if case .verified(let bytes, let destination) = event {
                        #expect(bytes == Int64(size))
                        #expect(destination == nil)
                    }
                case .source:
                    #expect(verificationEvents.count == (size == 0 ? 0 : (size + 4_095) / 4_096))
                    #expect(verificationEvents.allSatisfy {
                        if case .verified(_, nil) = $0 { return true }
                        return false
                    })
                case .sourceAndDestination:
                    #expect(verificationEvents.allSatisfy {
                        if case .verified(_, let destination) = $0 { return destination != nil }
                        return false
                    })
                }
                if mode == .sourceAndDestination {
                    #expect(capture.verifiedWithoutDestinationBytes == 0)
                }
            }
        }
    }

    @Test func sourceMutationIsCaughtOnlyByModesThatReread() throws {
        let original = Data(repeating: 0x11, count: 4_097)
        let changed = Data(repeating: 0x22, count: original.count)

        for mode in VerificationMode.allCases {
            let temporaryDirectory = try TemporaryDirectory()
            defer { temporaryDirectory.remove() }

            let source = temporaryDirectory.url.appendingPathComponent("source.bin")
            try original.write(to: source)
            let destinations = try (0..<2).map { index -> URL in
                let directory = temporaryDirectory.url.appendingPathComponent("destination-\(index)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                return directory.appendingPathComponent("source.bin")
            }
            var engine = CopyEngine(chunkSize: 1_024)
            engine.mode = mode
            engine.afterCopyHook = { url, _ in
                try changed.write(to: url, options: .atomic)
            }

            if mode == .transfer {
                let hash = try engine.copyAndVerify(source: source, destinations: destinations) { _ in }
                #expect(hash == XXHash64.hash(original))
                for destination in destinations {
                    #expect(try Data(contentsOf: destination) == original)
                    #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                }
            } else {
                do {
                    _ = try engine.copyAndVerify(source: source, destinations: destinations) { _ in }
                    Issue.record("Expected a source reread mismatch for \(mode.rawValue).")
                } catch let TransferError.sourceRereadMismatch(path, first, second) {
                    #expect(path == source.path)
                    #expect(first == XXHash64.hash(original))
                    #expect(second == XXHash64.hash(changed))
                } catch {
                    Issue.record("Expected sourceRereadMismatch, got \(error).")
                }

                for destination in destinations {
                    #expect(!FileManager.default.fileExists(atPath: destination.path))
                    #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                }
            }
        }
    }

    @Test func destinationCorruptionIsCaughtOnlyBySourceAndDestinationMode() throws {
        let original = Data(repeating: 0x31, count: 4_097)
        let corrupted = Data(repeating: 0x73, count: original.count)

        // Transfer only checks destination size; Source rereads the source but not the destination.
        for mode in VerificationMode.allCases {
            let temporaryDirectory = try TemporaryDirectory()
            defer { temporaryDirectory.remove() }

            let source = temporaryDirectory.url.appendingPathComponent("source.bin")
            try original.write(to: source)
            let destinations = try (0..<2).map { index -> URL in
                let directory = temporaryDirectory.url.appendingPathComponent("destination-\(index)")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                return directory.appendingPathComponent("source.bin")
            }
            var engine = CopyEngine(chunkSize: 1_024)
            engine.mode = mode
            engine.afterCopyHook = { _, temporaryDestinations in
                try corrupted.write(to: temporaryDestinations[0], options: .atomic)
            }

            if mode == .sourceAndDestination {
                do {
                    _ = try engine.copyAndVerify(source: source, destinations: destinations) { _ in }
                    Issue.record("Expected a destination checksum mismatch.")
                } catch let TransferError.destinationChecksumMismatch(path, expected, actual) {
                    #expect(path == destinations[0].path)
                    #expect(expected == XXHash64.hash(original))
                    #expect(actual == XXHash64.hash(corrupted))
                } catch {
                    Issue.record("Expected destinationChecksumMismatch, got \(error).")
                }
                for destination in destinations {
                    #expect(!FileManager.default.fileExists(atPath: destination.path))
                    #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                }
            } else {
                let hash = try engine.copyAndVerify(source: source, destinations: destinations) { _ in }
                #expect(hash == XXHash64.hash(original))
                #expect(try Data(contentsOf: destinations[0]) == corrupted)
                #expect(try Data(contentsOf: destinations[1]) == original)
                for destination in destinations {
                    #expect(noPartialFiles(in: destination.deletingLastPathComponent()))
                }
            }
        }
    }

    @Test func destinationWriteFailureNamesDestinationAndCleansAllPartials() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        try testData(count: 8_192).write(to: source)
        let writable = temporaryDirectory.url.appendingPathComponent("writable")
        let readOnly = temporaryDirectory.url.appendingPathComponent("read-only")
        try FileManager.default.createDirectory(at: writable, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: readOnly, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnly.path)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnly.path)

        let writableFile = writable.appendingPathComponent("source.bin")
        let readOnlyFile = readOnly.appendingPathComponent("source.bin")
        do {
            _ = try CopyEngine(chunkSize: 1_024).copyAndVerify(
                source: source,
                destinations: [writableFile, readOnlyFile]
            ) { _ in }
            Issue.record("Expected the read-only destination to reject a temporary file.")
        } catch let TransferError.ioError(path, operation, _) {
            #expect(path.hasPrefix(readOnly.path))
            #expect(operation == "open")
        } catch {
            Issue.record("Expected ioError for the read-only destination, got \(error).")
        }

        #expect(!FileManager.default.fileExists(atPath: writableFile.path))
        #expect(!FileManager.default.fileExists(atPath: readOnlyFile.path))
        #expect(noPartialFiles(in: writable))
        #expect(noPartialFiles(in: readOnly))
    }

    @Test func directoryAtFinalPathMakesRenameFailAndCleansTemporaryFile() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        let finalURL = destinationDirectory.appendingPathComponent("source.bin")
        try testData(count: 513).write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: finalURL, withIntermediateDirectories: true)

        do {
            _ = try CopyEngine(chunkSize: 128).copyAndVerify(
                source: source,
                destinations: [finalURL]
            ) { _ in }
            Issue.record("Expected rename to reject a directory at the final file path.")
        } catch let TransferError.ioError(path, operation, _) {
            #expect(path == finalURL.path)
            #expect(operation == "rename")
        } catch {
            Issue.record("Expected a rename ioError, got \(error).")
        }

        #expect(FileManager.default.fileExists(atPath: finalURL.path))
        #expect((try FileManager.default.attributesOfItem(atPath: finalURL.path)[.type] as? FileAttributeType) == .typeDirectory)
        #expect(noPartialFiles(in: destinationDirectory))
    }

    @Test func invalidConfigurationAndMissingDestinationParentReportIOErrors() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        try Data("data".utf8).write(to: source)
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("missing-parent")
        let destination = destinationDirectory.appendingPathComponent("source.bin")

        do {
            _ = try CopyEngine(chunkSize: 0).copyAndVerify(
                source: source,
                destinations: [destination],
                progress: { _ in }
            )
            Issue.record("Expected a non-positive chunk size to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == source.path)
            #expect(operation == "allocate buffer")
            #expect(reason == "The chunk size must be greater than zero.")
        }

        do {
            _ = try CopyEngine().copyAndVerify(
                source: source,
                destinations: [],
                progress: { _ in }
            )
            Issue.record("Expected an empty destination list to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == source.path)
            #expect(operation == "copy")
            #expect(reason == "No destinations were provided.")
        }

        do {
            _ = try CopyEngine(chunkSize: 64).copyAndVerify(
                source: source,
                destinations: [destination],
                progress: { _ in }
            )
            Issue.record("Expected opening a temporary destination with no parent to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == destinationDirectory.appendingPathComponent(".source.bin.keykode-partial").path)
            #expect(operation == "open")
            #expect(!reason.isEmpty)
        }
    }

    @Test func sourceAndDestinationReadFailuresCleanTemporaryFiles() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        try Data("source data".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let destination = destinationDirectory.appendingPathComponent("source.bin")

        var sourceMutationEngine = CopyEngine(chunkSize: 1_024, mode: .source)
        sourceMutationEngine.afterCopyHook = { source, _ in
            try FileManager.default.removeItem(at: source)
        }
        do {
            _ = try sourceMutationEngine.copyAndVerify(
                source: source,
                destinations: [destination],
                progress: { _ in }
            )
            Issue.record("Expected reopening a removed source to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == source.path)
            #expect(operation == "open")
            #expect(!reason.isEmpty)
        }
        #expect(noPartialFiles(in: destinationDirectory))
        #expect(!FileManager.default.fileExists(atPath: destination.path))

        try Data("source data".utf8).write(to: source)
        var destinationMutationEngine = CopyEngine(chunkSize: 1_024, mode: .sourceAndDestination)
        destinationMutationEngine.afterCopyHook = { _, temporaryDestinations in
            try FileManager.default.removeItem(at: temporaryDestinations[0])
        }
        do {
            _ = try destinationMutationEngine.copyAndVerify(
                source: source,
                destinations: [destination],
                progress: { _ in }
            )
            Issue.record("Expected reading a removed temporary destination to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path.hasSuffix(".source.bin.keykode-partial"))
            #expect(operation == "open")
            #expect(!reason.isEmpty)
        }
        #expect(noPartialFiles(in: destinationDirectory))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func oversizedBufferAllocationReportsAnIOError() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        try Data("source data".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        do {
            _ = try CopyEngine(chunkSize: Int.max).copyAndVerify(
                source: source,
                destinations: [destinationDirectory.appendingPathComponent("source.bin")],
                progress: { _ in }
            )
            Issue.record("Expected an impossible buffer allocation to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == source.path)
            #expect(operation == "allocate buffer")
            #expect(!reason.isEmpty)
        }
        #expect(noPartialFiles(in: destinationDirectory))
    }

    @Test func unexpectedWriterErrorIsMappedAndTemporaryFilesAreCleaned() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        try Data("source data".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let destination = destinationDirectory.appendingPathComponent(source.lastPathComponent)
        let temporaryDestination = destinationDirectory.appendingPathComponent(".source.bin.keykode-partial")
        let engine = CopyEngine(chunkSize: 1_024, writeOperation: { _, _, _, _ in
            throw UnexpectedCopyWriterError.expected
        })

        do {
            _ = try engine.copyAndVerify(source: source, destinations: [destination], progress: { _ in })
            Issue.record("Expected a non-transfer writer error to be mapped.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == temporaryDestination.path)
            #expect(operation == "write")
            #expect(!reason.isEmpty)
        }

        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(noPartialFiles(in: destinationDirectory))
    }

    @Test func unexpectedTemporaryFileSizeIsReportedAndRemoved() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        let contents = Data("source data".utf8)
        try contents.write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let destination = destinationDirectory.appendingPathComponent(source.lastPathComponent)
        let temporaryDestination = destinationDirectory.appendingPathComponent(".source.bin.keykode-partial")
        let truncator = TestFileTruncator()

        do {
            _ = try CopyEngine(chunkSize: 1_024).copyAndVerify(
                source: source,
                destinations: [destination],
                progress: { progress in
                    if case .wrote = progress {
                        truncator.truncate(temporaryDestination)
                    }
                }
            )
            Issue.record("Expected a destination size mismatch to fail.")
        } catch let TransferError.destinationSizeMismatch(path, expected, actual) {
            #expect(path == temporaryDestination.path)
            #expect(expected == Int64(contents.count))
            #expect(actual == 0)
        }

        #expect(truncator.failure == nil)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(noPartialFiles(in: destinationDirectory))
    }

    @Test func missingSourceDuringDatePreservationFailsAfterCommit() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let source = temporaryDirectory.url.appendingPathComponent("source.bin")
        let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
        let contents = Data("source data".utf8)
        try contents.write(to: source)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let destination = destinationDirectory.appendingPathComponent(source.lastPathComponent)
        var engine = CopyEngine(chunkSize: 1_024, mode: .transfer)
        engine.afterCopyHook = { source, _ in
            try FileManager.default.removeItem(at: source)
        }

        do {
            _ = try engine.copyAndVerify(source: source, destinations: [destination], progress: { _ in })
            Issue.record("Expected reading removed source metadata to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == source.path)
            #expect(operation == "read file dates")
            #expect(!reason.isEmpty)
        }

        #expect(try Data(contentsOf: destination) == contents)
        #expect(noPartialFiles(in: destinationDirectory))
    }

    @Test func cancellationInEachChunkLoopRemovesPartialAndFinalFiles() throws {
        let cancellationPoints: [(VerificationMode, Int)] = [
            (.transfer, 3),
            (.source, 9),
            (.sourceAndDestination, 14)
        ]

        for (mode, cancelOnCheck) in cancellationPoints {
            let temporaryDirectory = try TemporaryDirectory()
            defer { temporaryDirectory.remove() }
            let source = temporaryDirectory.url.appendingPathComponent("source.bin")
            let destinationDirectory = temporaryDirectory.url.appendingPathComponent("destination")
            try Data(repeating: 0x3a, count: 4_096).write(to: source)
            try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
            let destination = destinationDirectory.appendingPathComponent(source.lastPathComponent)
            let checks = CancellationCheckCounter(cancelOnCheck: cancelOnCheck)
            let engine = CopyEngine(chunkSize: 1_024, mode: mode)
            var wasCancelled = false

            do {
                _ = try engine.copyAndVerify(
                    source: source,
                    destinations: [destination],
                    isCancelled: { checks.shouldCancel() },
                    progress: { _ in }
                )
                Issue.record("Expected cancellation during \(mode.rawValue).")
            } catch TransferError.cancelled {
                wasCancelled = true
            }

            #expect(wasCancelled)
            #expect(!FileManager.default.fileExists(atPath: destination.path))
            #expect(noPartialFiles(in: destinationDirectory))
        }
    }
}

private final class CopyProgressCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [CopyProgress] = []

    var wroteBytes: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return events.reduce(Int64(0)) { total, event in
            if case .wrote(let bytes) = event {
                return total + bytes
            }
            return total
        }
    }

    var verifiedWithoutDestinationBytes: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return events.reduce(Int64(0)) { total, event in
            if case .verified(let bytes, nil) = event {
                return total + bytes
            }
            return total
        }
    }

    var verifiedEvents: [CopyProgress] {
        lock.lock()
        defer { lock.unlock() }
        return events.filter {
            if case .verified = $0 { return true }
            return false
        }
    }

    func verifiedBytes(destination index: Int) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        return events.reduce(Int64(0)) { total, event in
            if case .verified(let bytes, let destination) = event,
               destination == nil || destination == index {
                return total + bytes
            }
            return total
        }
    }

    func record(_ progress: CopyProgress) {
        lock.lock()
        defer { lock.unlock() }
        events.append(progress)
    }
}

private func noPartialFiles(in directory: URL) -> Bool {
    !filesInDirectory(directory).contains { $0.lastPathComponent.hasSuffix(".keykode-partial") }
}

private func testData(count: Int) -> Data {
    Data((0..<count).map { UInt8(($0 * 37 + 11) % 251) })
}

private final class TestFileTruncator: @unchecked Sendable {
    private let lock = NSLock()
    private var didTruncate = false
    private var errorMessage: String?

    var failure: String? {
        lock.lock()
        defer { lock.unlock() }
        return errorMessage
    }

    func truncate(_ url: URL) {
        lock.lock()
        guard !didTruncate else {
            lock.unlock()
            return
        }
        didTruncate = true
        lock.unlock()

        do {
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: 0)
            try handle.close()
        } catch {
            lock.lock()
            errorMessage = error.localizedDescription
            lock.unlock()
        }
    }
}

private enum UnexpectedCopyWriterError: Error {
    case expected
}

private final class CancellationCheckCounter: @unchecked Sendable {
    private let lock = NSLock()
    private let cancelOnCheck: Int
    private var checkCount = 0

    init(cancelOnCheck: Int) {
        self.cancelOnCheck = cancelOnCheck
    }

    func shouldCancel() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        checkCount += 1
        return checkCount >= cancelOnCheck
    }
}
