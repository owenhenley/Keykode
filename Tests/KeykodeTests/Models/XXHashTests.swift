import Foundation
import Testing
@testable import Keykode

@Suite
struct XXHashTests {
    // Reference vectors generated with xxhsum 0.8.3; commands and outputs are in the handoff report.
    @Test func xxHash64ReferenceVectors() {
        let largeData = Data((0..<10_000).map { UInt8($0 % 251) })

        #expect(XXHash64.hash(Data()) == 0xef46db3751d8e999)
        #expect(XXHash64.hash(Data("abc".utf8)) == 0x44bc2cf5ad770999)
        #expect(XXHash64.hash(largeData) == 0xb3dba2084c8288c4)
    }

    @Test func xxHash64ChangesWithSeed() {
        let data = Data("seeded hash input".utf8)
        #expect(XXHash64.hash(data, seed: 0) != XXHash64.hash(data, seed: 42))
    }

    @Test func nilBufferMatchesTheEmptyXXH64Vector() {
        #expect(XXHash64.hash(nil, count: 0) == 0xef46db3751d8e999)
    }

    @Test func hashesDataSlicesWithNonzeroStartIndex() {
        let bytes = Data((0..<128).map(UInt8.init))
        let slice = bytes[5..<100]
        let freshCopy = Data(slice)

        #expect(slice.startIndex == 5)
        #expect(XXHash64.hash(slice) == XXHash64.hash(freshCopy))
    }

    @Test func xxHash64StreamMatchesReferenceVectorInputsAcrossChunkSplits() throws {
        let inputs = [
            Data(),
            Data("abc".utf8),
            Data((0..<10_000).map { UInt8($0 % 251) })
        ]
        let chunkSizes = [1, 7, 13, 257, 1_003]

        for input in inputs {
            let expected = XXHash64.hash(input)
            for chunkSize in chunkSizes {
                let stream = try XXHash64Stream(path: "test input")
                input.withUnsafeBytes { bytes in
                    var offset = 0
                    while offset < bytes.count {
                        let count = min(chunkSize, bytes.count - offset)
                        stream.update(
                            UnsafeRawBufferPointer(
                                start: bytes.baseAddress!.advanced(by: offset),
                                count: count
                            )
                        )
                        offset += count
                    }
                }
                #expect(stream.digest() == expected)
            }
        }
    }

    @Test func streamAllocationFailureIsReportedAsAnIOError() {
        do {
            _ = try XXHash64Stream(path: "/source/clip.mov", stateFactory: { nil })
            Issue.record("Expected a failed XXH64 state allocation to report an error.")
        } catch let TransferError.ioError(path, operation, reason) {
            #expect(path == "/source/clip.mov")
            #expect(operation == "allocate hash state")
            #expect(reason == "Could not allocate XXH64 state.")
        } catch {
            Issue.record("Expected an ioError, got \(error).")
        }
    }
}
