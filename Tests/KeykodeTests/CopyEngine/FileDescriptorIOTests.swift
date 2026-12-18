import Foundation
import Testing
@testable import Keykode

@Suite
struct FileDescriptorIOTests {
    @Test func readsWritesSynchronizesAndRenamesThroughDescriptorHelpers() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let input = Data("descriptor I/O".utf8)
        let source = temporaryDirectory.url.appendingPathComponent("source")
        let temporary = temporaryDirectory.url.appendingPathComponent("temporary")
        let final = temporaryDirectory.url.appendingPathComponent("final")
        try input.write(to: source)

        var sourceDescriptor = try FileDescriptorIO.openReadOnly(at: source.path)
        try FileDescriptorIO.disableCache(on: sourceDescriptor, path: source.path)
        #expect(try FileDescriptorIO.fileSize(of: sourceDescriptor, path: source.path) == Int64(input.count))
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: input.count, alignment: 8)
        defer { buffer.deallocate() }
        let count = try FileDescriptorIO.read(
            from: sourceDescriptor,
            into: buffer,
            capacity: input.count,
            path: source.path
        )
        #expect(count == input.count)
        #expect(Data(bytes: buffer, count: count) == input)
        #expect(try FileDescriptorIO.read(
            from: sourceDescriptor,
            into: buffer,
            capacity: input.count,
            path: source.path
        ) == 0)
        try FileDescriptorIO.close(&sourceDescriptor, path: source.path)
        #expect(sourceDescriptor == -1)

        var destinationDescriptor = try FileDescriptorIO.openForWriting(at: temporary.path)
        try input.withUnsafeBytes { bytes in
            let baseAddress = try #require(bytes.baseAddress)
            try FileDescriptorIO.write(
                UnsafeMutableRawPointer(mutating: baseAddress),
                count: bytes.count,
                to: destinationDescriptor,
                path: temporary.path
            )
        }
        try FileDescriptorIO.synchronize(destinationDescriptor, path: temporary.path)
        #expect(try FileDescriptorIO.fileSize(of: destinationDescriptor, path: temporary.path) == Int64(input.count))
        try FileDescriptorIO.close(&destinationDescriptor, path: temporary.path)
        try FileDescriptorIO.rename(from: temporary.path, to: final.path)

        #expect(try Data(contentsOf: final) == input)
        #expect(!FileManager.default.fileExists(atPath: temporary.path))
    }

    @Test func openAndRenameFailuresMapToTransferIOErrors() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let missing = temporaryDirectory.url.appendingPathComponent("missing")
        let destination = temporaryDirectory.url.appendingPathComponent("destination")

        do {
            _ = try FileDescriptorIO.openReadOnly(at: missing.path)
            Issue.record("Expected opening a missing file to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == missing.path)
            #expect(operation == "open")
            #expect(!reason.isEmpty)
        }

        do {
            try FileDescriptorIO.rename(from: missing.path, to: destination.path)
            Issue.record("Expected renaming a missing file to fail.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == destination.path)
            #expect(operation == "rename")
            #expect(!reason.isEmpty)
        }
    }

    @Test func descriptorFailuresMapToOperationSpecificErrors() throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }
        let path = temporaryDirectory.url.appendingPathComponent("closed").path
        let closedDescriptor = Int32.max
        var descriptor: Int32 = -1
        try FileDescriptorIO.close(&descriptor, path: path)

        do {
            try FileDescriptorIO.disableCache(on: closedDescriptor, path: path)
            Issue.record("Expected cache configuration on a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "fcntl(F_NOCACHE)")
            #expect(!reason.isEmpty)
        }

        do {
            try FileDescriptorIO.synchronize(closedDescriptor, path: path)
            Issue.record("Expected synchronization on a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "fsync")
            #expect(!reason.isEmpty)
        }

        do {
            _ = try FileDescriptorIO.fileSize(of: closedDescriptor, path: path)
            Issue.record("Expected fstat on a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "fstat")
            #expect(!reason.isEmpty)
        }

        let buffer = UnsafeMutableRawPointer.allocate(byteCount: 8, alignment: 8)
        defer { buffer.deallocate() }
        do {
            _ = try FileDescriptorIO.read(from: closedDescriptor, into: buffer, capacity: 8, path: path)
            Issue.record("Expected reading a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "read")
            #expect(!reason.isEmpty)
        }

        do {
            try FileDescriptorIO.write(buffer, count: 1, to: closedDescriptor, path: path)
            Issue.record("Expected writing to a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "write")
            #expect(!reason.isEmpty)
        }

        var invalidClose = closedDescriptor
        do {
            try FileDescriptorIO.close(&invalidClose, path: path)
            Issue.record("Expected closing a closed descriptor to fail.")
        } catch let TransferError.ioError(errorPath, operation, reason) {
            #expect(errorPath == path)
            #expect(operation == "close")
            #expect(!reason.isEmpty)
            #expect(invalidClose == -1)
        }
    }
}
