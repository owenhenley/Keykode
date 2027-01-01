import Foundation

struct DriveInfo: Identifiable, Equatable, Sendable {
    let id = UUID()
    let name: String
    let path: String
    let size: Int64
    let totalSize: Int64
    let availableSize: Int64
    let url: URL
    let isDirectory: Bool
    let isVolume: Bool

    init(
        name: String,
        path: String,
        size: Int64,
        url: URL,
        isDirectory: Bool = true,
        isVolume: Bool = false,
        totalSize: Int64 = 0,
        availableSize: Int64 = 0
    ) {
        self.name = name
        self.path = path
        self.size = size
        self.url = url
        self.isDirectory = isDirectory
        self.isVolume = isVolume
        self.totalSize = totalSize
        self.availableSize = availableSize
    }

    static func from(url: URL) -> DriveInfo? {
        do {
            let resourceValues = try url.resourceValues(forKeys: [
                .nameKey,
                .fileSizeKey,
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
                .isDirectoryKey,
                .isVolumeKey
            ])

            return from(
                url: url,
                resourceValues: resourceValues,
                isDirectory: resourceValues.isDirectory,
                isVolume: resourceValues.isVolume
            )
        } catch {
            return nil
        }
    }

    static func from(
        url: URL,
        resourceValues: URLResourceValues,
        isDirectory directoryValue: Bool?,
        isVolume volumeValue: Bool? = nil
    ) -> DriveInfo {
        let isDirectory = directoryValue ?? false
        let name = resourceValues.name ?? url.lastPathComponent

        let size: Int64
        let totalSize: Int64
        let availableSize: Int64
        if isDirectory {
            let totalCapacity = resourceValues.volumeTotalCapacity ?? 0
            let availableCapacity = resourceValues.volumeAvailableCapacity ?? 0
            size = Int64(totalCapacity - availableCapacity)
            totalSize = Int64(totalCapacity)
            availableSize = Int64(availableCapacity)
        } else {
            size = Int64(resourceValues.fileSize ?? 0)
            totalSize = 0
            availableSize = 0
        }

        return DriveInfo(
            name: name,
            path: url.path,
            size: size,
            url: url,
            isDirectory: isDirectory,
            isVolume: volumeValue ?? false,
            totalSize: totalSize,
            availableSize: availableSize
        )
    }

    var symbolName: String {
        if isVolume {
            return "externaldrive"
        }
        return isDirectory ? "folder" : "film"
    }

    static func == (lhs: DriveInfo, rhs: DriveInfo) -> Bool {
        lhs.id == rhs.id
    }
}
