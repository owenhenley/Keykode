import AppKit
import Foundation
import UniformTypeIdentifiers

enum DriveDropHandler {
    static func fileURL(from item: Any?) -> URL? {
        guard let data = item as? Data else { return nil }
        return URL(dataRepresentation: data, relativeTo: nil)
    }

    static func driveInfo(from url: URL, directoriesOnly: Bool) -> DriveInfo? {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let drive = DriveInfo.from(url: url),
              !directoriesOnly || drive.isDirectory else {
            return nil
        }
        return drive
    }

    static func drives(from urls: [URL], directoriesOnly: Bool) -> [DriveInfo] {
        urls.compactMap { driveInfo(from: $0, directoriesOnly: directoriesOnly) }
    }

    @discardableResult
    static func loadFirst(
        _ providers: [NSItemProvider],
        directoriesOnly: Bool,
        onComplete: @escaping @MainActor @Sendable ([DriveInfo]) -> Void
    ) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let drives = Self.fileURL(from: item)
                .flatMap { Self.driveInfo(from: $0, directoriesOnly: directoriesOnly) }
                .map { [$0] } ?? []
            DispatchQueue.main.async {
                onComplete(drives)
            }
        }
        return true
    }

    @discardableResult
    static func loadAll(
        _ providers: [NSItemProvider],
        directoriesOnly: Bool,
        onComplete: @escaping @MainActor @Sendable ([DriveInfo]) -> Void
    ) -> Bool {
        guard !providers.isEmpty else { return false }
        let results = DropResults(count: providers.count, onAdd: onComplete)
        for (index, provider) in providers.enumerated() {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let drive = Self.fileURL(from: item)
                    .flatMap { Self.driveInfo(from: $0, directoriesOnly: directoriesOnly) }
                results.complete(index: index, drive: drive)
            }
        }
        return true
    }
}

final class DropResults: @unchecked Sendable {
    private let lock = NSLock()
    private var drives: [DriveInfo?]
    private var completed: [Bool]
    private var remaining: Int
    private let onAdd: @MainActor @Sendable ([DriveInfo]) -> Void

    init(count: Int, onAdd: @escaping @MainActor @Sendable ([DriveInfo]) -> Void) {
        drives = Array(repeating: nil, count: count)
        completed = Array(repeating: false, count: count)
        remaining = count
        self.onAdd = onAdd
    }

    func complete(index: Int, drive: DriveInfo?) {
        lock.lock()
        guard drives.indices.contains(index), !completed[index] else {
            lock.unlock()
            return
        }
        completed[index] = true
        drives[index] = drive
        remaining -= 1
        let isComplete = remaining == 0
        let results = isComplete ? drives.compactMap { $0 } : []
        lock.unlock()

        if isComplete {
            DispatchQueue.main.async { [onAdd] in
                onAdd(results)
            }
        }
    }
}
