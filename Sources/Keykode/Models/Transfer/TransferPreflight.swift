import Foundation

struct TransferPreflight {
    func validate(source: DriveInfo, destinations: [DriveInfo]) throws {
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw TransferError.sourceNotAccessible(source.path)
        }

        for destination in destinations {
            guard FileManager.default.fileExists(atPath: destination.path) else {
                throw TransferError.destinationNotAccessible(destination.path)
            }

            let testFile = destination.url.appendingPathComponent(".keykode_write_test")
            do {
                try "test".write(to: testFile, atomically: true, encoding: .utf8)
                try FileManager.default.removeItem(at: testFile)
            } catch {
                throw TransferError.destinationNotWritable(destination.path)
            }
        }
    }
}
