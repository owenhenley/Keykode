import Foundation
import CXXHash

/// Swift wrapper for xxhash64
public struct XXHash64 {
    /// Calculate xxhash64 of data
    public static func hash(_ data: Data, seed: UInt64 = 0) -> UInt64 {
        return data.withUnsafeBytes { rawBuffer in
            hash(rawBuffer.baseAddress, count: rawBuffer.count, seed: seed)
        }
    }

    static func hash(
        _ baseAddress: UnsafeRawPointer?,
        count: Int,
        seed: UInt64 = 0
    ) -> UInt64 {
        guard let baseAddress else {
            return XXH64(nil, 0, seed)
        }
        return XXH64(baseAddress, count, seed)
    }
}

final class XXHash64Stream {
    private let state: OpaquePointer

    init(
        path: String,
        stateFactory: () -> OpaquePointer? = { XXH64_createState() }
    ) throws {
        guard let state = stateFactory() else {
            throw TransferError.ioError(
                path: path,
                operation: "allocate hash state",
                reason: "Could not allocate XXH64 state."
            )
        }
        self.state = state
        _ = XXH64_reset(state, 0)
    }

    deinit {
        _ = XXH64_freeState(state)
    }

    func update(_ buffer: UnsafeRawBufferPointer) {
        guard buffer.count > 0, let baseAddress = buffer.baseAddress else { return }
        _ = XXH64_update(state, baseAddress, buffer.count)
    }

    func digest() -> UInt64 {
        XXH64_digest(state)
    }
}
