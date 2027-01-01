import Foundation
import Testing
@testable import Keykode

let runHugeFileTests = ProcessInfo.processInfo.environment["KEYKODE_RUN_HUGE_FILE_TESTS"] == "1"

extension Trait where Self == ConditionTrait {
    /// Integration tests are opt-in and only run for version/tag verification.
    static var integration: ConditionTrait {
        .enabled(
            if: ProcessInfo.processInfo.environment["KEYKODE_RUN_INTEGRATION_TESTS"] == "1",
            "Set KEYKODE_RUN_INTEGRATION_TESTS=1 to run integration tests."
        )
    }
}

func deterministicData(count: Int) -> Data {
    var state: UInt64 = 0x9e3779b97f4a7c15
    var bytes = [UInt8]()
    bytes.reserveCapacity(count)
    for _ in 0..<count {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        bytes.append(UInt8(truncatingIfNeeded: state >> 32))
    }
    return Data(bytes)
}

func createSonyLikeCard(at root: URL) throws -> [String: Data] {
    let files: [String: Data] = [
        "PRIVATE/M4ROOT/CLIP/C0001.MP4": Data("clip 0001".utf8),
        "PRIVATE/M4ROOT/CLIP/C0001M01.XML": Data("clip metadata".utf8),
        "PRIVATE/M4ROOT/CLIP/C0002.MP4": Data("clip 0002 contents".utf8),
        "PRIVATE/M4ROOT/THMBNL/C0001T01.JPG": Data("thumbnail".utf8),
        "PRIVATE/M4ROOT/SUB/C0001S03.MP4": Data("subclip".utf8),
        "DCIM/100MSDCF/C0001.MP4": Data("dcim clip 0001".utf8)
    ]
    for (path, data) in files {
        try createFile(data, at: root.appendingPathComponent(path))
    }
    return files
}

enum TestLogWriteFailure: Error {
    case expected
}
