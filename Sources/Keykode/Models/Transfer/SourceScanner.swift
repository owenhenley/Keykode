import Foundation

struct ScanOptions: Sendable {
    let ignoredExtensions: Set<String>
    let collapseFolderStructure: Bool
}

struct SourceScan: Sendable {
    let files: [FileInfo]
    let skipped: [SkippedFileInfo]
    let directories: [String]
    let isDirectory: Bool
}

struct SourceScanner {
    func scan(_ url: URL, options: ScanOptions) throws -> SourceScan {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        var entries = isDirectory
            ? try scanDirectory(url, options: options)
            : try scanSingleFile(url, options: options)

        if isDirectory, options.collapseFolderStructure {
            let collapsedNames = try CollapsedNameResolver.collapsedNames(
                for: entries.files.map(\.relativePath)
            )
            entries.files = zip(entries.files, collapsedNames).map { file, collapsedName in
                FileInfo(
                    url: file.url,
                    relativePath: file.relativePath,
                    size: file.size,
                    destinationRelativePath: collapsedName
                )
            }
            entries.directories = []
        }

        return SourceScan(
            files: entries.files,
            skipped: entries.skipped,
            directories: entries.directories,
            isDirectory: isDirectory
        )
    }

    private func scanDirectory(_ url: URL, options: ScanOptions) throws -> ScanEntries {
        var entries = ScanEntries()
        let resourceKeys: [URLResourceKey] = [.nameKey, .isDirectoryKey, .fileSizeKey]
        var enumerationError: (url: URL, error: Error)?
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles],
            errorHandler: { errorURL, error in
                if enumerationError == nil {
                    enumerationError = (errorURL, error)
                }
                return false
            }
        ) else {
            throw TransferError.sourceReadFailed(
                url.path,
                "FileManager could not create a directory enumerator."
            )
        }

        while let itemURL = enumerator.nextObject() as? URL {
            let resourceValues: URLResourceValues
            do {
                resourceValues = try itemURL.resourceValues(forKeys: Set(resourceKeys))
            } catch {
                throw TransferError.sourceReadFailed(itemURL.path, error.localizedDescription)
            }

            let rootComponents = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
            let itemComponents = itemURL.resolvingSymlinksInPath().standardizedFileURL.pathComponents
            guard itemComponents.starts(with: rootComponents) else {
                throw TransferError.sourceNotAccessible(url.path)
            }
            let relativePath = itemComponents
                .dropFirst(rootComponents.count)
                .joined(separator: "/")

            if resourceValues.isDirectory ?? false {
                if relativePath == "ascmhl" {
                    enumerator.skipDescendants()
                } else if !options.collapseFolderStructure {
                    entries.directories.append(relativePath)
                }
                continue
            }
            if relativePath.hasPrefix("ascmhl/") {
                continue
            }

            append(
                FileInfo(
                    url: itemURL,
                    relativePath: relativePath,
                    size: Int64(resourceValues.fileSize ?? 0)
                ),
                to: &entries.files,
                skipped: &entries.skipped,
                options: options
            )
        }

        if let enumerationError {
            throw TransferError.sourceReadFailed(
                enumerationError.url.path,
                enumerationError.error.localizedDescription
            )
        }
        return entries
    }

    private func scanSingleFile(_ url: URL, options: ScanOptions) throws -> ScanEntries {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let fileSize = attributes[.size] as? NSNumber else {
            throw TransferError.sourceReadFailed(url.path, "File size could not be determined.")
        }
        var entries = ScanEntries()
        append(
            FileInfo(
                url: url,
                relativePath: url.lastPathComponent,
                size: fileSize.int64Value
            ),
            to: &entries.files,
            skipped: &entries.skipped,
            options: options
        )
        return entries
    }

    private func append(
        _ file: FileInfo,
        to files: inout [FileInfo],
        skipped: inout [SkippedFileInfo],
        options: ScanOptions
    ) {
        if AppSettings.shouldIgnoreFile(file.url, ignoredExtensions: options.ignoredExtensions) {
            skipped.append(SkippedFileInfo(file: file, reason: .ignoredExtension))
        } else if options.collapseFolderStructure && !FileClassifier.isVideo(file.url) {
            skipped.append(SkippedFileInfo(file: file, reason: .notVideoFile))
        } else {
            files.append(file)
        }
    }
}

private struct ScanEntries {
    var files: [FileInfo] = []
    var skipped: [SkippedFileInfo] = []
    var directories: [String] = []
}
